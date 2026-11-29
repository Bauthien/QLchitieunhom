import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/local/local_db.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../data/services/group_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../shared/notifications_screen.dart';
import '../../shared/settings_screen.dart';
import '../../../core/network/realtime_service.dart';
import '../../../widgets/pagination_bar.dart';
import '../../../widgets/product_card.dart';
import '../cart/cart_actions.dart';
import '../catalog/category_products_screen.dart';
import '../catalog/product_detail_screen.dart';
import '../catalog/search_screen.dart';
import '../groups/group_detail_screen.dart';

/// [CHỨC NĂNG] Trang chủ:
///  - Hiển thị danh mục sản phẩm
///  - Hiển thị sản phẩm mới nhất có phân trang
///  - Ô tìm kiếm, icon giỏ hàng có số lượng
///  - Sản phẩm đã xem gần đây (đọc từ SQLite trên máy)
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _pageSize = 8;
  final _catalog = CatalogService();
  final _groupService = GroupService();

  late Future<List<Category>> _categories;
  late Future<Paged<Product>> _products;
  Future<List<GroupSummary>>? _groups;
  List<Product> _recent = [];
  int _page = 1;
  final _productsKey = GlobalKey();
  final _budgetKey = GlobalKey<PersonalBudgetCardState>();
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _loadAll();
    // Admin thêm / sửa / xóa sản phẩm, danh mục: trang chủ tự cập nhật. Đơn, nhóm đổi: cập nhật thẻ chi tiêu.
    _realtime = RealtimeService.instance.events.where((e) => e.isCatalog || e.isOrder || e.isGroup).listen((e) {
      if (!mounted) return;
      if (e.isCatalog) {
        setState(_loadAll);
      } else {
        setState(() => _groups = _groupService.myGroups());
        _budgetKey.currentState?.reload();
      }
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _loadAll() {
    _categories = _catalog.categories();
    _products = _catalog.products(page: _page, pageSize: _pageSize);
    _groups = _groupService.myGroups();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      final list = await LocalDb.instance.recentProducts();
      if (mounted) setState(() => _recent = list);
    } catch (e) {
      debugPrint('SQLite lỗi: $e');
    }
  }

  Future<void> _clearRecent() async {
    await LocalDb.instance.clearRecentProducts();
    await _loadRecent();
  }

  Future<void> _refresh() async {
    setState(_loadAll);
    _budgetKey.currentState?.reload();
    await _products;
  }

  void _goToPage(int p) {
    setState(() {
      _page = p;
      _products = _catalog.products(page: p, pageSize: _pageSize);
    });
    final ctx = _productsKey.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
  }

  Future<void> _openProduct(Product p) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id)));
    _loadRecent(); // quay lại trang chủ thì cập nhật mục "Đã xem gần đây"
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(child: _Header(name: user.fullName)),
          SliverToBoxAdapter(
            child: ResponsiveCenter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _groupBanner(),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: PersonalBudgetCard(key: _budgetKey, hideWhenUnset: true),
                  ),
                  SectionTitle('Danh mục sản phẩm'),
                  _categoryList(),
                  if (_recent.isNotEmpty) _recentList(),
                  SectionTitle('Sản phẩm mới nhất', key: _productsKey),
                  _productGrid(),
                  const SizedBox(height: 24),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  /// Thẻ tóm tắt chi tiêu nhóm (nối phần "mua sắm" với "chi tiêu nhóm").
  Widget _groupBanner() {
    return FutureBuilder<List<GroupSummary>>(
      future: _groups,
      builder: (context, snap) {
        final groups = snap.data ?? [];
        if (groups.isEmpty) return const SizedBox(height: 4);
        final g = groups.first;
        final ratio = g.monthlyBudget > 0 ? (g.spentThisMonth / g.monthlyBudget).clamp(0.0, 1.0) : 0.0;
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupDetailScreen(groupId: g.id))),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.groups_rounded, color: AppColors.accent),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Chi tiêu tháng này · ${g.name}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text.rich(TextSpan(children: [
                        TextSpan(text: Fmt.money(g.spentThisMonth),
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.navy)),
                        if (g.monthlyBudget > 0)
                          TextSpan(text: ' / ${Fmt.money(g.monthlyBudget)}', style: TextStyle(color: AppColors.textSecondary)),
                      ])),
                      if (g.monthlyBudget > 0) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 6,
                            backgroundColor: AppColors.primarySoft,
                            color: ratio > 0.9 ? AppColors.danger : AppColors.primary,
                          ),
                        ),
                      ],
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _categoryList() {
    return FutureBuilder<List<Category>>(
      future: _categories,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _refresh);
        if (!snap.hasData) return const SizedBox(height: 110, child: LoadingView());
        final cats = snap.data!;
        if (cats.isEmpty) return const Text('Chưa có danh mục');
        return SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _CategoryTile(
              category: cats[i],
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryProductsScreen(category: cats[i]))),
            ),
          ),
        );
      },
    );
  }

  /// Danh sách ngang các sản phẩm đã xem (dữ liệu lấy từ bảng SQLite recent_products).
  Widget _recentList() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('Đã xem gần đây', actionText: 'Xóa', onAction: _clearRecent),
      SizedBox(
        height: 172,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _recent.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final p = _recent[i];
            return SizedBox(
              width: 120,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openProduct(p),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 120,
                    height: 110,
                    child: AppImage(
                      url: p.imageUrl,
                      seed: p.name,
                      icon: productIcon(p.name, p.categoryName),
                      radius: BorderRadius.circular(14),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(Fmt.money(p.price),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.accent)),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _productGrid() {
    return FutureBuilder<Paged<Product>>(
      future: _products,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _refresh);
        if (!snap.hasData) return const SizedBox(height: 240, child: LoadingView());
        final data = snap.data!;
        if (data.items.isEmpty) return const EmptyView(icon: Icons.inventory_2_outlined, title: 'Chưa có sản phẩm');
        return Column(children: [
          ProductGrid(products: data.items, onTap: _openProduct, onAddToCart: (p) => addToCart(context, p)),
          PaginationBar(page: data.page, totalPages: data.totalPages, totalItems: data.totalItems, onPageChanged: _goToPage),
        ]);
      },
    );
  }
}

class _Header extends StatelessWidget {
  final String name;
  const _Header({required this.name});

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greet = hour < 11 ? 'Chào buổi sáng' : (hour < 18 ? 'Chào buổi chiều' : 'Chào buổi tối');
    return Container(
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 16, 0, 22),
      decoration: const BoxDecoration(
        gradient: AppColors.headerGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: ResponsiveCenter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$greet,', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                ]),
              ),
              Container(
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                child: const NotificationBell(color: Colors.white),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                child: CartIconButton(color: Colors.white, onPressed: () => openCart(context)),
              ),
            ]),
            const SizedBox(height: 16),
            // Ô tìm kiếm -> mở màn hình tìm kiếm
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    SizedBox(width: 10),
                    Text('Tìm gạo, nước suối, giấy in...', style: TextStyle(color: AppColors.textHint)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Category category;
  final VoidCallback onTap;
  const _CategoryTile({required this.category, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              color: AppColors.surface,
            ),
            child: AppImage(
              url: category.imageUrl,
              seed: category.name,
              icon: categoryIcon(category.name),
              radius: BorderRadius.circular(19),
            ),
          ),
          const SizedBox(height: 8),
          Text(category.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2)),
        ]),
      ),
    );
  }
}
