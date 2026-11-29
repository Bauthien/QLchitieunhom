import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import 'group_debts_screen.dart';

/// Thành viên dùng trong form chia tiền.
typedef MemberRef = ({int id, String name});

/// Danh mục gợi ý cho khoản thu chi tự ghi.
const kExpenseCategories = ['Ăn uống', 'Thực phẩm', 'Điện nước', 'Tiền nhà', 'Đi lại', 'Giải trí', 'Học tập', 'Sinh hoạt', 'Khác'];

/// Nội dung hay dùng: bấm một cái là điền sẵn nội dung và danh mục.
const _kQuickTitles = [
  ('Tiền điện', 'Điện nước', Icons.bolt_rounded),
  ('Tiền nước', 'Điện nước', Icons.water_drop_outlined),
  ('Tiền nhà', 'Tiền nhà', Icons.home_outlined),
  ('Đi chợ', 'Thực phẩm', Icons.shopping_basket_outlined),
  ('Ăn uống', 'Ăn uống', Icons.restaurant_rounded),
  ('Tiền mạng', 'Sinh hoạt', Icons.wifi_rounded),
  ('Vé xe / xăng', 'Đi lại', Icons.directions_bus_outlined),
  ('Đi chơi', 'Giải trí', Icons.celebration_outlined),
];

String _short(String name) => name.trim().split(' ').last;

/// Giải thích thu chi tự ghi (khác với đơn hàng trong app).
Future<void> showExpenseHelp(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Thu chi của nhóm dùng để làm gì?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy),
          ),
          const SizedBox(height: 10),
          const Text(
            'Ghi các khoản tiêu chung ngoài app (tiền điện, đi chợ, vé xe...) để app tự chia và cộng vào công nợ. '
            'Đơn mua trong app đã tự tính, không cần ghi lại.',
          ),
          const SizedBox(height: 12),
          const Text('• Khoản chi: một người bỏ tiền ra trả hộ, những người được chọn cùng chịu.'),
          const Text('• Khoản thu: một người đang giữ tiền chung (bán ve chai, tiền hoàn...), tiền đó chia lại cho mọi người.'),
          const Text('• Mặc định chia đều. Muốn chia khác (người ăn nhiều, người ở phòng to...) thì mở "Chia không đều".'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: const Text(
              'Ví dụ: An trả tiền điện 300.000 ₫, chia đều 3 người → An đã trả hộ 300.000 ₫, mỗi người chịu 100.000 ₫. '
              'Bình và Chi mỗi người nợ An 100.000 ₫, hiện ở trang Công nợ.',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(c);
              showDebtHelp(context);
            },
            icon: const Icon(Icons.help_outline_rounded),
            label: const Text('Công nợ được tính thế nào?'),
          ),
        ],
      ),
    ),
  ),
);

/// [MEMBER] Thu chi nhóm tự ghi (ngoài đơn mua trong app): tiền điện, tiền chợ, vé xe, tiền bán ve chai...
/// [members] để trống thì tự tải danh sách thành viên (mở từ thông báo).
class GroupExpensesScreen extends StatefulWidget {
  final int groupId;
  final List<MemberRef>? members;

  /// Trưởng / phó nhóm: được sửa, xóa khoản của người khác.
  final bool canManage;
  const GroupExpensesScreen({super.key, required this.groupId, this.members, this.canManage = false});

  @override
  State<GroupExpensesScreen> createState() => _GroupExpensesScreenState();
}

class _GroupExpensesScreenState extends State<GroupExpensesScreen> {
  final _service = GroupService();
  late Future<Paged<GroupExpense>> _future;
  Future<ExpenseSummary>? _summary;
  List<MemberRef> _members = [];
  bool _canManage = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _page = 1;
  StreamSubscription<RealtimeEvent>? _realtime;
  // Tìm kiếm và lọc (ẩn sau nút "Lọc")
  final _search = TextEditingController();
  Timer? _debounce;
  bool _showFilters = false;
  bool _wholeYear = false;
  String? _type;
  String? _category;
  int? _paidBy;

  bool get _filtering => _search.text.trim().isNotEmpty || _type != null || _category != null || _paidBy != null || _wholeYear;

  @override
  void initState() {
    super.initState();
    _members = widget.members ?? [];
    _canManage = widget.canManage;
    if (widget.members == null) {
      _service
          .detail(widget.groupId)
          .then((g) {
            if (mounted) {
              setState(() {
                _members = [for (final m in g.members) (id: m.userId, name: m.name)];
                _canManage = g.canManage;
              });
            }
          })
          .catchError((_) {});
    }
    _load();
    _realtime = RealtimeService.instance.events.where((e) => e.isGroup && e.groupId == widget.groupId).listen((_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _load() {
    _future = _service.expenses(
      widget.groupId,
      month: _wholeYear ? null : _month.month,
      year: _month.year,
      page: _page,
      search: _search.text.trim(),
      type: _type,
      category: _category,
      paidById: _paidBy,
    );
    _summary = _service.expenseSummary(widget.groupId, month: _month.month, year: _month.year);
  }

  void _reloadFirstPage() => setState(() {
    _page = 1;
    _load();
  });

  void _moveMonth(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _page = 1;
    _load();
  });

  /// Thanh tìm kiếm + lọc: loại, danh mục, người trả, cả năm.
  Widget _filters() {
    Widget dropdown<T>(String hint, T? value, List<(T, String)> items, ValueChanged<T?> onChanged) => DropdownButtonHideUnderline(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: value == null ? AppColors.border : AppColors.primary),
        ),
        child: DropdownButton<T?>(
          value: value,
          hint: Text(hint, style: const TextStyle(fontSize: 13)),
          isDense: true,
          items: [
            DropdownMenuItem<T?>(value: null, child: Text('$hint: tất cả', style: const TextStyle(fontSize: 13))),
            for (final i in items)
              DropdownMenuItem<T?>(
                value: i.$1,
                child: Text(i.$2, style: const TextStyle(fontSize: 13)),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _reloadFirstPage);
            },
            decoration: InputDecoration(
              hintText: 'Tìm theo nội dung, ghi chú...',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        _reloadFirstPage();
                      },
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final t in const [(null, 'Tất cả'), ('Expense', 'Khoản chi'), ('Income', 'Khoản thu')])
                FilterPill(
                  label: t.$2,
                  selected: _type == t.$1,
                  onTap: () {
                    _type = t.$1;
                    _reloadFirstPage();
                  },
                ),
              dropdown<String>('Danh mục', _category, [for (final c in kExpenseCategories) (c, c)], (v) {
                _category = v;
                _reloadFirstPage();
              }),
              dropdown<int>('Người trả', _paidBy, [for (final m in _members) (m.id, m.name)], (v) {
                _paidBy = v;
                _reloadFirstPage();
              }),
              FilterPill(
                label: 'Cả năm ${_month.year}',
                selected: _wholeYear,
                onTap: () {
                  _wholeYear = !_wholeYear;
                  _reloadFirstPage();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Thẻ tóm tắt tháng: nhóm chi / thu bao nhiêu, bạn đã trả hộ bao nhiêu, phần của bạn bao nhiêu.
  Widget _summaryCard() => FutureBuilder<ExpenseSummary>(
    future: _summary,
    builder: (context, snap) {
      final s = snap.data;
      if (s == null) return const SizedBox(height: 8);
      Widget cell(String label, double v, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Fmt.money(v),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color),
              ),
            ),
          ],
        ),
      );
      // Chênh lệch riêng các khoản tự ghi trong tháng (khoản thu ngược chiều khoản chi)
      final diff = s.myPaid - s.myShare + s.myIncomeShare - s.myIncomeHeld;
      final hasIncome = s.myIncomeHeld > 0 || s.myIncomeShare > 0;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [cell('Nhóm đã chi', s.totalExpense, AppColors.accent), cell('Nhóm đã thu', s.totalIncome, AppColors.success)],
                ),
                const Divider(height: 20),
                Row(children: [cell('Bạn trả hộ', s.myPaid, AppColors.primaryDark), cell('Phần chi của bạn', s.myShare, AppColors.navy)]),
                if (hasIncome) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      cell('Tiền thu bạn đang giữ', s.myIncomeHeld, AppColors.danger),
                      cell('Phần thu bạn được chia', s.myIncomeShare, AppColors.success),
                    ],
                  ),
                ],
                if (s.count > 0 && (s.myPaid > 0 || s.myShare > 0 || hasIncome)) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${diff.abs() < 1
                        ? 'Tính riêng các khoản tháng này: bạn không nợ ai.'
                        : diff > 0
                        ? 'Tính riêng các khoản tháng này: mọi người cần trả lại bạn ${Fmt.money(diff)}.'
                        : 'Tính riêng các khoản tháng này: bạn cần trả ${Fmt.money(-diff)}.'}'
                    '${s.myIncomeHeld > 0 ? ' Tiền thu bạn giữ là tiền chung, nên bị trừ vào phần của bạn.' : ''}'
                    ' Số cuối cùng (cả đơn hàng, quỹ, các tháng khác) xem ở Công nợ.',
                    style: TextStyle(fontSize: 13, color: diff < -1 ? AppColors.danger : AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Future<void> _openForm([GroupExpense? e]) async {
    if (_members.isEmpty) return showSnack(context, 'Đang tải danh sách thành viên, thử lại sau giây lát');
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(groupId: widget.groupId, members: _members, expense: e),
      ),
    );
    if (saved == true && mounted) setState(_load);
  }

  Future<void> _delete(GroupExpense e) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa khoản',
      message: 'Xóa "${e.title}" ${Fmt.money(e.amount)}? Công nợ sẽ được tính lại.',
      confirmText: 'Xóa',
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.deleteExpense(widget.groupId, e.id), success: 'Đã xóa') && mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().user?.id;
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thu chi của nhóm'),
        actions: [
          IconButton(
            tooltip: 'Tìm / lọc',
            onPressed: () => setState(() => _showFilters = !_showFilters),
            icon: Badge(isLabelVisible: _filtering, child: const Icon(Icons.filter_list_rounded)),
          ),
          IconButton(tooltip: 'Hướng dẫn', onPressed: () => showExpenseHelp(context), icon: const Icon(Icons.help_outline_rounded)),
          const HomeButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi khoản mới'),
      ),
      body: ResponsiveCenter(
        maxWidth: 860,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  IconButton.outlined(onPressed: () => _moveMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(
                    child: Text(
                      _wholeYear ? 'Năm ${_month.year}' : 'Tháng ${_month.month}/${_month.year}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                    ),
                  ),
                  IconButton.outlined(onPressed: isCurrent ? null : () => _moveMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
                ],
              ),
            ),
            if (_showFilters || _filtering) _filters(),
            Expanded(
              child: FutureBuilder<Paged<GroupExpense>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(_load));
                  if (!snap.hasData) return const LoadingView();
                  final data = snap.data!;
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      if (!_wholeYear) _summaryCard(),
                      if (data.items.isEmpty)
                        _filtering
                            ? const EmptyView(icon: Icons.search_off_rounded, title: 'Không có khoản nào khớp bộ lọc')
                            : EmptyView(
                                icon: Icons.receipt_long_outlined,
                                title: 'Chưa có khoản nào tháng này',
                                message:
                                    'Ai trả hộ cả nhóm (tiền điện, đi chợ...) thì bấm "Ghi khoản mới". App tự chia đều và tính ai nợ ai.',
                                action: OutlinedButton.icon(
                                  onPressed: () => showExpenseHelp(context),
                                  icon: const Icon(Icons.help_outline_rounded),
                                  label: const Text('Xem cách dùng'),
                                ),
                              ),
                      for (final e in data.items)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                          child: _ExpenseCard(
                            expense: e,
                            me: me,
                            canEdit: _canManage || e.createdById == me || e.paidById == me,
                            onEdit: () => _openForm(e),
                            onDelete: () => _delete(e),
                          ),
                        ),
                      if (data.totalPages > 1)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: PaginationBar(
                            page: data.page,
                            totalPages: data.totalPages,
                            totalItems: data.totalItems,
                            onPageChanged: (p) => setState(() {
                              _page = p;
                              _load();
                            }),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpenseCard extends StatelessWidget {
  final GroupExpense expense;
  final int? me;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ExpenseCard({required this.expense, required this.me, required this.canEdit, required this.onEdit, required this.onDelete});

  static const _modeLabel = {'Equal': 'chia đều', 'Exact': 'chia theo số tiền', 'Percent': 'chia theo %', 'Shares': 'chia theo phần'};

  /// Câu dễ hiểu: ai trả, chia mấy người, bạn liên quan thế nào.
  String _sentence() {
    final e = expense;
    final payer = e.paidById == me ? 'Bạn' : e.paidByName;
    final mine = e.shares.where((s) => s.userId == me).firstOrNull;
    final how = '${_modeLabel[e.splitMode] ?? e.splitMode} ${e.shares.length} người';
    if (e.isIncome) {
      if (e.paidById == me) {
        final give = e.shares
            .where((s) => s.userId != me && s.amount > 0)
            .map((s) => '${_short(s.name)} ${Fmt.money(s.amount)}')
            .join(', ');
        return 'Bạn đang giữ tiền, $how → bạn cần đưa ${give.isEmpty ? 'không ai' : give}.';
      }
      return '$payer đang giữ tiền, $how${mine != null ? ' → $payer cần đưa bạn ${Fmt.money(mine.amount)}' : ''}.';
    }
    if (e.paidById == me) {
      final others = e.shares.where((s) => s.userId != me).fold<double>(0, (a, s) => a + s.amount);
      return 'Bạn trả hộ, $how${others > 0 ? ' → mọi người trả lại bạn ${Fmt.money(others)}' : ''}.';
    }
    if (mine != null) return '$payer trả hộ, $how → bạn nợ ${_short(e.paidByName)} ${Fmt.money(mine.amount)}.';
    return '$payer trả hộ, $how (bạn không phải chịu).';
  }

  @override
  Widget build(BuildContext context) {
    final e = expense;
    final color = e.isIncome ? AppColors.success : AppColors.accent;
    // Câu màu đỏ khi bạn là người phải đưa tiền: khoản chi người khác trả hộ, hoặc khoản thu bạn đang giữ
    final owe = e.isIncome
        ? e.paidById == me && e.shares.any((s) => s.userId != me)
        : e.paidById != me && e.shares.any((s) => s.userId == me);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(e.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                      ),
                      Text(
                        '${e.isIncome ? 'Khoản thu' : e.category} · ${Fmt.date(e.date)}',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${e.isIncome ? '+' : ''}${Fmt.money(e.amount)}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16),
                ),
                if (canEdit)
                  PopupMenuButton<String>(
                    onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Sửa')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Xóa', style: TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _sentence(),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: owe ? AppColors.danger : AppColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in e.shares)
                  Pill(
                    text: '${s.userId == me ? 'Bạn' : _short(s.name)}: ${Fmt.money(s.amount)}',
                    color: s.userId == me ? AppColors.accent : AppColors.textSecondary,
                  ),
              ],
            ),
            if (e.note != null) ...[
              const SizedBox(height: 6),
              Text(e.note!, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
            if (e.receiptUrl != null) ...[
              const SizedBox(height: 8),
              InkWell(
                onTap: () => showDialog(
                  context: context,
                  builder: (c) => Dialog(
                    child: InkWell(
                      onTap: () => Navigator.pop(c),
                      child: AppImage(url: e.receiptUrl, fit: BoxFit.contain, radius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppImage(url: e.receiptUrl, width: 44, height: 44, radius: BorderRadius.circular(8)),
                    const SizedBox(width: 8),
                    const Text(
                      'Xem ảnh hóa đơn',
                      style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Form ghi / sửa khoản thu chi. Bố cục theo câu hỏi: Khoản gì? Bao nhiêu? Ai trả? Chia cho ai?
/// Mặc định chia đều cho cả nhóm; chia không đều và chi tiết (danh mục, ngày, ghi chú, ảnh) để trong phần mở rộng.
class ExpenseFormScreen extends StatefulWidget {
  final int groupId;
  final List<MemberRef> members;
  final GroupExpense? expense;
  const ExpenseFormScreen({super.key, required this.groupId, required this.members, this.expense});

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  static const _categories = kExpenseCategories;
  static const _modes = [('Equal', 'Chia đều'), ('Exact', 'Số tiền'), ('Percent', 'Phần trăm'), ('Shares', 'Theo phần')];

  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _values = <int, TextEditingController>{};
  final _selected = <int>{};
  int? _me;
  String _type = 'Expense';
  String _category = 'Khác';
  // Người dùng tự chọn danh mục rồi thì không tự đoán theo nội dung nữa
  bool _categoryPicked = false;

  /// Đoán danh mục theo nội dung vừa gõ (VD "tiền điện tháng 11" -> Điện nước).
  static String? _guessCategory(String title) {
    final t = title.toLowerCase();
    bool has(List<String> words) => words.any(t.contains);
    if (has(['điện', 'nước', 'dien', 'nuoc'])) return 'Điện nước';
    if (has(['nhà', 'phòng', 'trọ', 'nha tro'])) return 'Tiền nhà';
    if (has(['chợ', 'rau', 'thịt', 'cá', 'gạo', 'trứng', 'cho '])) return 'Thực phẩm';
    if (has(['ăn', 'uống', 'cơm', 'bún', 'phở', 'trà sữa', 'cafe', 'cà phê', 'lẩu', 'nhậu'])) return 'Ăn uống';
    if (has(['xe', 'xăng', 'grab', 'taxi', 'vé tàu', 'máy bay', 'gửi xe'])) return 'Đi lại';
    if (has(['phim', 'chơi', 'karaoke', 'du lịch', 'game', 'sinh nhật'])) return 'Giải trí';
    if (has(['sách', 'học', 'photo', 'in tài liệu', 'khóa học'])) return 'Học tập';
    if (has(['mạng', 'wifi', 'internet', 'gas', 'rác', 'giặt', 'xà phòng', 'giấy vệ sinh'])) return 'Sinh hoạt';
    return null;
  }
  String _mode = 'Equal';
  late int _paidBy;
  DateTime _date = DateTime.now();
  bool _saving = false;
  // Ảnh hóa đơn: ảnh mới chọn, hoặc bỏ ảnh đang có
  XFile? _receipt;
  Uint8List? _receiptBytes;
  bool _removeReceipt = false;

  Future<void> _pickReceipt() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    final b = await f.readAsBytes();
    setState(() {
      _receipt = f;
      _receiptBytes = b;
      _removeReceipt = false;
    });
  }

  /// Thành viên hiện tại, cộng người đã rời nhóm nhưng có trong khoản đang sửa (giữ nguyên phần của họ).
  late final List<MemberRef> _members;

  @override
  void initState() {
    super.initState();
    _me = context.read<AuthProvider>().user?.id;
    final e = widget.expense;
    _members = [
      ...widget.members,
      if (e != null)
        for (final s in e.shares)
          if (!widget.members.any((m) => m.id == s.userId)) (id: s.userId, name: '${s.name} (đã rời)'),
      if (e != null && !widget.members.any((m) => m.id == e.paidById) && !e.shares.any((s) => s.userId == e.paidById))
        (id: e.paidById, name: '${e.paidByName} (đã rời)'),
    ];
    for (final m in _members) {
      _values[m.id] = TextEditingController();
    }
    if (e == null) {
      _paidBy = _members.any((m) => m.id == _me) ? _me! : _members.first.id;
      _selected.addAll(_members.map((m) => m.id));
    } else {
      _type = e.type;
      _title.text = e.title;
      _amount.text = Fmt.money(e.amount).replaceAll(' ₫', '');
      _category = e.category;
      _categoryPicked = true; // đang sửa khoản cũ: giữ danh mục đã chọn
      if (!_categories.contains(_category)) _category = 'Khác';
      _mode = e.splitMode;
      _paidBy = e.paidById;
      _date = e.date;
      _note.text = e.note ?? '';
      for (final s in e.shares) {
        _selected.add(s.userId);
        _values[s.userId]?.text = _mode == 'Exact' ? Fmt.money(s.value).replaceAll(' ₫', '') : _num(s.value);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _amount, _note, ..._values.values]) {
      c.dispose();
    }
    super.dispose();
  }

  String _nameOf(int id) => id == _me ? 'Bạn' : _short(_members.firstWhere((m) => m.id == id, orElse: () => (id: id, name: '?')).name);

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  double get _total => Validators.parseNumber(_amount.text).toDouble();
  double _valueOf(int id) => _mode == 'Exact'
      ? Validators.parseNumber(_values[id]!.text).toDouble()
      : double.tryParse(_values[id]!.text.replaceAll(',', '.')) ?? 0;

  /// Xem trước số tiền từng người chịu (giống cách server tính).
  Map<int, double> get _preview {
    final ids = _members.map((m) => m.id).where(_selected.contains).toList();
    if (ids.isEmpty || _total <= 0) return {};
    switch (_mode) {
      case 'Exact':
        return {for (final id in ids) id: _valueOf(id)};
      case 'Percent':
      case 'Shares':
        final sum = ids.fold<double>(0, (a, id) => a + _valueOf(id));
        if (sum <= 0) return {for (final id in ids) id: 0};
        return {for (final id in ids) id: (_total * _valueOf(id) / sum).floorToDouble()};
      default:
        final each = (_total / ids.length).floorToDouble();
        return {for (var i = 0; i < ids.length; i++) ids[i]: each + (i == 0 ? _total - each * ids.length : 0)};
    }
  }

  /// Câu báo lỗi chia tiền (null nếu ổn).
  String? get _splitError {
    if (_selected.isEmpty) return 'Chọn ít nhất một người';
    final ids = _selected.toList();
    final sum = ids.fold<double>(0, (a, id) => a + _valueOf(id));
    if (_mode == 'Exact' && sum != _total) return 'Tổng từng người ${Fmt.money(sum)} phải bằng ${Fmt.money(_total)}';
    if (_mode == 'Percent' && (sum - 100).abs() > 0.01) return 'Tổng phần trăm đang là ${_num(sum)}%, cần đúng 100%';
    if (_mode == 'Shares' && ids.any((id) => _valueOf(id) <= 0)) return 'Mỗi người cần ít nhất 1 phần';
    return null;
  }

  void _setMode(String m) => setState(() {
    _mode = m;
    // Điền sẵn giá trị gợi ý cho cách chia mới
    final ids = _selected.toList();
    // Phần trăm chia đều, phần lẻ dồn cho người đầu để tổng đúng 100%
    final base = ids.isEmpty ? 0.0 : (10000 / ids.length).floor() / 100;
    for (var i = 0; i < ids.length; i++) {
      _values[ids[i]]!.text = switch (m) {
        'Percent' => _num(i == 0 ? ((100 - base * (ids.length - 1)) * 100).round() / 100 : base),
        'Shares' => '1',
        _ => '',
      };
    }
  });

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final err = _splitError;
    if (err != null) return showSnack(context, err, error: true);
    setState(() => _saving = true);
    try {
      final service = GroupService();
      final id = await service.saveExpense(
        widget.groupId,
        id: widget.expense?.id,
        type: _type,
        title: _title.text.trim(),
        amount: _total,
        category: _category,
        paidById: _paidBy,
        date: _date,
        splitMode: _mode,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        shares: [
          for (final m in _members)
            if (_selected.contains(m.id)) (m.id, _mode == 'Equal' ? 1 : _valueOf(m.id)),
        ],
      );
      if (_receipt != null) {
        await service.uploadReceipt(widget.groupId, id, _receipt!);
      } else if (_removeReceipt && widget.expense?.receiptUrl != null) {
        await service.deleteReceipt(widget.groupId, id);
      }
      if (!mounted) return;
      showSnack(context, widget.expense == null ? 'Đã ghi khoản mới, công nợ đã được cập nhật' : 'Đã lưu thay đổi');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Ô ảnh hóa đơn: xem ảnh đang có / ảnh mới chọn, chọn ảnh khác, bỏ ảnh.
  Widget _receiptPicker() {
    final existing = !_removeReceipt && _receipt == null ? widget.expense?.receiptUrl : null;
    final hasImage = _receiptBytes != null || existing != null;
    return Row(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: _receiptBytes != null
              ? Image.memory(_receiptBytes!, fit: BoxFit.cover)
              : existing != null
              ? AppImage(url: existing)
              : Icon(Icons.receipt_long_outlined, color: AppColors.textHint),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ảnh hóa đơn (không bắt buộc)', style: TextStyle(fontWeight: FontWeight.w600)),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _pickReceipt,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(hasImage ? 'Chọn ảnh khác' : 'Đính kèm ảnh'),
                  ),
                  if (hasImage)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                      onPressed: () => setState(() {
                        _receipt = null;
                        _receiptBytes = null;
                        _removeReceipt = true;
                      }),
                      child: const Text('Bỏ ảnh'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Câu xem trước kết quả: ai trả lại ai bao nhiêu sau khi lưu khoản này.
  Widget _resultPreview(Map<int, double> preview) {
    if (preview.isEmpty) {
      return Text('Nhập số tiền để xem mỗi người phải trả bao nhiêu.', style: TextStyle(color: AppColors.textSecondary));
    }
    final income = _type == 'Income';
    final payer = _nameOf(_paidBy);
    final lines = <String>[
      for (final en in preview.entries)
        if (en.key != _paidBy && en.value > 0)
          income
              ? '$payer đưa ${_nameOf(en.key).replaceFirst('Bạn', 'bạn')} ${Fmt.money(en.value)}'
              : '${_nameOf(en.key)} trả lại ${payer.replaceFirst('Bạn', 'bạn')} ${Fmt.money(en.value)}',
    ];
    final mine = preview[_paidBy];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            income
                ? '$payer đang giữ ${Fmt.money(_total)}, sau khi lưu:'
                : '$payer trả ${Fmt.money(_total)}${mine != null ? ', phần của ${payer == 'Bạn' ? 'bạn' : payer} ${Fmt.money(mine)}' : ''}. Sau khi lưu:',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          if (lines.isEmpty) const Text('• Không ai nợ ai từ khoản này.'),
          for (final l in lines) Text('• $l'),
          const SizedBox(height: 4),
          Text(
            'Số này được cộng vào trang Công nợ, cuối kỳ thanh toán một lần.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _question(String n, String text) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 8),
    child: Row(
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppColors.primary,
          child: Text(n, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.navy),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final err = _total > 0 ? _splitError : null;
    final income = _type == 'Income';
    final allSelected = _selected.length == _members.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.expense == null ? 'Ghi khoản thu chi' : 'Sửa khoản thu chi'),
        actions: [
          IconButton(tooltip: 'Hướng dẫn', onPressed: () => showExpenseHelp(context), icon: const Icon(Icons.help_outline_rounded)),
          const HomeButton(),
        ],
      ),
      body: Form(
        key: _form,
        child: ResponsiveCenter(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Expense', label: Text('Khoản chi'), icon: Icon(Icons.north_east_rounded)),
                  ButtonSegment(value: 'Income', label: Text('Khoản thu'), icon: Icon(Icons.south_west_rounded)),
                ],
                selected: {_type},
                onSelectionChanged: (v) => setState(() => _type = v.first),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _question('1', income ? 'Tiền gì?' : 'Chi cho việc gì?'),
                      if (!income && widget.expense == null) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final q in _kQuickTitles)
                              ActionChip(
                                avatar: Icon(q.$3, size: 18),
                                label: Text(q.$1),
                                onPressed: () => setState(() {
                                  _title.text = q.$1;
                                  _category = q.$2;
                                  _categoryPicked = true;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextFormField(
                        controller: _title,
                        onChanged: (v) {
                          final guess = _guessCategory(v);
                          if (!_categoryPicked && guess != null && guess != _category) setState(() => _category = guess);
                        },
                        validator: (v) => Validators.required(v, 'nội dung'),
                        decoration: InputDecoration(
                          labelText: income ? 'Nội dung (VD: Bán ve chai)' : 'Nội dung (VD: Tiền điện tháng 11)',
                          prefixIcon: const Icon(Icons.edit_note_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _question('2', 'Bao nhiêu tiền?'),
                      TextFormField(
                        controller: _amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                        onChanged: (_) => setState(() {}),
                        validator: (v) => Validators.parseNumber(v ?? '') < 1000 ? 'Số tiền tối thiểu 1.000 ₫' : null,
                        decoration: const InputDecoration(labelText: 'Số tiền (₫)', prefixIcon: Icon(Icons.payments_outlined)),
                      ),
                      const SizedBox(height: 14),
                      _question('3', income ? 'Ai đang giữ tiền?' : 'Ai đã trả tiền?'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in _members)
                            ChoiceChip(
                              label: Text(m.id == _me ? 'Bạn' : m.name),
                              selected: _paidBy == m.id,
                              onSelected: (_) => setState(() => _paidBy = m.id),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(child: _question('4', income ? 'Chia cho ai?' : 'Ai cùng chịu?')),
                          TextButton(
                            onPressed: () => setState(() {
                              if (allSelected) {
                                _selected.clear();
                              } else {
                                _selected.addAll(_members.map((m) => m.id));
                              }
                            }),
                            child: Text(allSelected ? 'Bỏ chọn hết' : 'Cả nhóm'),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in _members)
                            FilterChip(
                              label: Text(
                                '${m.id == _me ? 'Bạn' : m.name}${preview.containsKey(m.id) ? ' · ${Fmt.money(preview[m.id]!)}' : ''}',
                              ),
                              selected: _selected.contains(m.id),
                              onSelected: (v) => setState(() => v ? _selected.add(m.id) : _selected.remove(m.id)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _resultPreview(preview),
                      if (err != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            err,
                            style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ExpansionTile(
                  initiallyExpanded: _mode != 'Equal',
                  leading: const Icon(Icons.call_split_rounded),
                  title: Text(
                    _mode == 'Equal' ? 'Chia không đều?' : 'Cách chia: ${_modes.firstWhere((m) => m.$1 == _mode).$2}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Theo số tiền, phần trăm hoặc số phần mỗi người'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<String>(
                        segments: [for (final m in _modes) ButtonSegment(value: m.$1, label: Text(m.$2))],
                        selected: {_mode},
                        onSelectionChanged: (v) => _setMode(v.first),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(switch (_mode) {
                      'Exact' => 'Nhập số tiền từng người, tổng phải đúng bằng số tiền.',
                      'Percent' => 'Nhập % từng người, tổng 100%.',
                      'Shares' => 'VD: An 2 phần, Bình 1 phần → An chịu gấp đôi Bình.',
                      _ => 'Đang chia đều cho những người được chọn ở trên.',
                    }, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    if (_mode != 'Equal')
                      for (final m in _members)
                        if (_selected.contains(m.id))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(m.id == _me ? 'Bạn' : m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                ),
                                SizedBox(
                                  width: 120,
                                  child: TextField(
                                    controller: _values[m.id],
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setState(() {}),
                                    textAlign: TextAlign.right,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      suffixText: switch (_mode) {
                                        'Percent' => '%',
                                        'Shares' => 'phần',
                                        _ => '₫',
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: 100,
                                  child: Text(
                                    preview.containsKey(m.id) ? Fmt.money(preview[m.id]!) : '',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(color: AppColors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: ExpansionTile(
                  initiallyExpanded: widget.expense != null && (widget.expense!.note != null || widget.expense!.receiptUrl != null),
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('Thêm chi tiết', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('$_category · ${Fmt.date(_date)} · ghi chú, ảnh hóa đơn'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey(_category),
                            initialValue: _category,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Danh mục', prefixIcon: Icon(Icons.category_outlined)),
                            items: [for (final c in _categories) DropdownMenuItem(value: c, child: Text(c))],
                            onChanged: (v) => setState(() {
                              _category = v!;
                              _categoryPicked = true;
                            }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: _pickDate,
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Ngày', prefixIcon: Icon(Icons.event_outlined)),
                              child: Text(Fmt.date(_date)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _note,
                      decoration: const InputDecoration(
                        labelText: 'Ghi chú (không bắt buộc)',
                        prefixIcon: Icon(Icons.sticky_note_2_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _receiptPicker(),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
