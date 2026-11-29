import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/local/local_db.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/common.dart';
import '../cart/cart_actions.dart';
import 'paged_products_view.dart';

/// [CHỨC NĂNG] Tìm kiếm sản phẩm (có phân trang). Tìm không dấu: "ca phe" -> "Cà phê".
/// Lịch sử tìm kiếm lưu bằng SQLite trên máy (bảng search_history).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _catalog = CatalogService();
  final _controller = TextEditingController();
  Timer? _debounce;
  Future<Paged<Product>>? _future;
  String _keyword = '';
  String _sort = 'newest';
  int _page = 1;
  List<String> _history = [];

  static const _suggestions = ['Gạo', 'Nước suối', 'Cà phê', 'Giấy in', 'Ổ cắm', 'Vé xem phim'];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final h = await LocalDb.instance.searchHistory();
      if (mounted) setState(() => _history = h);
    } catch (e) {
      debugPrint('SQLite lỗi: $e');
    }
  }

  /// Lưu từ khóa vào SQLite rồi tải lại danh sách lịch sử.
  Future<void> _saveKeyword(String v) async {
    if (v.trim().isEmpty) return;
    try {
      await LocalDb.instance.addSearch(v);
    } catch (_) {}
    await _loadHistory();
  }

  Future<void> _removeKeyword(String v) async {
    await LocalDb.instance.removeSearch(v);
    await _loadHistory();
  }

  Future<void> _clearHistory() async {
    await LocalDb.instance.clearSearchHistory();
    await _loadHistory();
  }

  /// Bấm Enter hoặc chọn gợi ý/lịch sử: tìm và lưu từ khóa.
  void _submit(String v) {
    _debounce?.cancel();
    _controller.text = v;
    _search(v);
    _saveKeyword(v);
  }

  @override
  void dispose() {
    // Gõ xong mà không bấm Enter thì vẫn lưu từ khóa cuối cùng khi rời màn hình.
    if (_keyword.isNotEmpty) LocalDb.instance.addSearch(_keyword).catchError((_) {});
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(v));
  }

  void _search(String v, {int page = 1}) {
    setState(() {
      _keyword = v.trim();
      _page = page;
      _future = _keyword.isEmpty ? null : _catalog.products(search: _keyword, sort: _sort, page: _page, pageSize: 12);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          onSubmitted: _submit,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Tìm kiếm sản phẩm...',
            prefixIcon: const Icon(Icons.search_rounded),
            isDense: true,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _controller.clear();
                      _search('');
                    },
                  ),
          ),
        ),
        actions: [
          CartIconButton(onPressed: () => openCart(context)),
          const SizedBox(width: 8),
          const HomeButton(),
        ],
      ),
      body: PagedProductsView(
        future: _future,
        sort: _sort,
        onSortChanged: (s) {
          _sort = s;
          _search(_keyword);
        },
        onPageChanged: (p) => _search(_keyword, page: p),
        onRetry: () => _search(_keyword, page: _page),
        emptyView: _keyword.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_history.isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tìm kiếm gần đây',
                            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
                          ),
                        ),
                        TextButton(onPressed: _clearHistory, child: const Text('Xóa tất cả')),
                      ],
                    ),
                    for (final h in _history)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(Icons.history_rounded, color: AppColors.textSecondary),
                        title: Text(h),
                        trailing: IconButton(
                          tooltip: 'Xóa khỏi lịch sử',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => _removeKeyword(h),
                        ),
                        onTap: () => _submit(h),
                      ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    'Gợi ý tìm kiếm',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _suggestions)
                        ActionChip(
                          avatar: const Icon(Icons.trending_up_rounded, size: 18, color: AppColors.primary),
                          label: Text(s),
                          onPressed: () => _submit(s),
                        ),
                    ],
                  ),
                ],
              )
            : EmptyView(icon: Icons.search_off_rounded, title: 'Không tìm thấy "$_keyword"', message: 'Hãy thử từ khóa khác'),
      ),
    );
  }
}
