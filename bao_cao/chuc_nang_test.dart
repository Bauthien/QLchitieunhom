import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qlchitieunhom/models/app_theme.dart';
import 'package:qlchitieunhom/models/expense.dart';
import 'package:qlchitieunhom/models/group.dart';
import 'package:qlchitieunhom/models/group_member.dart';
import 'package:qlchitieunhom/providers/group_provider.dart';
import 'package:qlchitieunhom/screens/auth/login_screen.dart';
import 'package:qlchitieunhom/screens/auth/register_screen.dart';
import 'package:qlchitieunhom/screens/expense/add_expense_screen.dart';
import 'package:qlchitieunhom/screens/group/group_detail_screen.dart';
import 'package:qlchitieunhom/screens/group/create_group_screen.dart';
import 'package:qlchitieunhom/screens/home/home_screen.dart';
import 'package:qlchitieunhom/services/auth_service.dart';
import 'package:qlchitieunhom/services/group_service.dart';
import 'package:qlchitieunhom/utils/amount_parser.dart';
import 'package:qlchitieunhom/utils/format_helper.dart';
import 'package:qlchitieunhom/utils/permission_helper.dart';

/// Thay GroupService trong kiểm thử: giữ dữ liệu trong bộ nhớ, phát lại qua
/// Stream như Firestore.
class FakeGroupService implements GroupService {
  @override
  String uid = 'u1';
  @override
  String get userName => 'Tân';

  final _groups = <String, Group>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  Object? failWith;
  bool hang = false;
  int _n = 0;

  FakeGroupService() {
    _groups['g1'] = Group(id: 'g1', name: 'Phòng trọ 301', inviteCode: 'PT3XYZ',
      members: [
        GroupMember(userId: 'u1', name: 'Tân', role: GroupRole.owner),
        GroupMember(userId: 'u2', name: 'Minh', role: GroupRole.manager),
        GroupMember(userId: 'u3', name: 'Lan', role: GroupRole.member),
        GroupMember(userId: 'u4', name: 'Hùng', role: GroupRole.member),
      ],
      expenses: [
        _e('e1', 'Tiền điện tháng 10', 650000, 'Điện nước', 'u1', 1, ExpenseStatus.approved),
        _e('e2', 'Đi chợ nấu ăn', 320000, 'Ăn uống', 'u3', 3, ExpenseStatus.pending),
        _e('e3', 'Mua nước lọc', 90000, 'Ăn uống', 'u4', 4, ExpenseStatus.pending),
      ]);
    _groups['g2'] = Group(id: 'g2', name: 'Du lịch Đà Lạt', inviteCode: 'DL2026',
      members: [
        GroupMember(userId: 'u1', name: 'Tân', role: GroupRole.member),
        GroupMember(userId: 'u5', name: 'Trang', role: GroupRole.owner),
      ],
      expenses: [_e('e4', 'Đặt homestay', 2400000, 'Nhà ở', 'u5', 2, ExpenseStatus.approved)]);
    _groups['g3'] = Group(id: 'g3', name: 'Câu lạc bộ', inviteCode: 'CLB234',
      members: [GroupMember(userId: 'u6', name: 'An', role: GroupRole.owner)], expenses: []);
  }
  static Expense _e(String id, String t, double a, String c, String p, int d, ExpenseStatus s) =>
    Expense(id: id, title: t, amount: a, category: c, paidBy: p, date: DateTime(2026, 11, d), status: s);

  Stream<T> _watch<T>(T Function() f) => Stream<T>.multi((c) {
    c.add(f());
    final s = _changes.stream.listen((_) => c.add(f()));
    c.onCancel = s.cancel;
  });
  Future<void> _do(void Function() f) async {
    if (failWith != null) throw failWith!;
    if (hang) return Completer<void>().future;
    f();
    _changes.add(null);
  }
  bool _mine(Group g) => g.members.any((m) => m.userId == uid);

  @override
  Stream<List<Group>> myGroups() => _watch(() => [
    for (final g in _groups.values) if (_mine(g)) g.copyWith(members: [], expenses: [])]);
  @override
  Stream<List<GroupMember>> members(String groupId) => _watch(() => _groups[groupId]!.members);
  @override
  Stream<List<Expense>> expenses(String groupId) => _watch(() => _groups[groupId]!.expenses);
  @override
  Future<void> createGroup({required String name, String description = '', double monthlyBudget = 0}) =>
    _do(() { _groups['n'] = Group(id: 'n', name: name, inviteCode: 'ABC234', monthlyBudget: monthlyBudget,
      members: [GroupMember(userId: uid, name: userName, role: GroupRole.owner)], expenses: []); });
  @override
  Future<String?> joinByCode(String code) async {
    for (final g in _groups.values.toList()) {
      if (g.inviteCode != code.trim().toUpperCase()) continue;
      if (_mine(g)) return 'Bạn đã ở trong nhóm này rồi';
      await _do(() => _groups[g.id] = g.copyWith(members: [...g.members,
        GroupMember(userId: uid, name: userName, role: GroupRole.member)]));
      return null;
    }
    return 'Mã mời không tồn tại';
  }
  @override
  Future<void> changeRole(String groupId, String userId, GroupRole role) => _do(() {
    final g = _groups[groupId]!;
    _groups[groupId] = g.copyWith(members: [for (final m in g.members)
      m.userId == userId ? GroupMember(userId: userId, name: m.name, role: role) : m]);
  });
  @override
  Future<void> addExpense(String groupId, Expense e, {required bool autoApprove}) => _do(() {
    final g = _groups[groupId]!;
    _groups[groupId] = g.copyWith(expenses: [Expense(id: 'x${_n++}', title: e.title, amount: e.amount,
      category: e.category, paidBy: e.paidBy, date: e.date, note: e.note,
      status: autoApprove ? ExpenseStatus.approved : ExpenseStatus.pending), ...g.expenses]);
  });
  @override
  Future<void> setExpenseStatus(String groupId, String expenseId, ExpenseStatus status, {String? reason}) => _do(() {
    final g = _groups[groupId]!;
    _groups[groupId] = g.copyWith(expenses: [for (final e in g.expenses)
      e.id == expenseId ? e.copyWith(status: status, rejectReason: reason) : e]);
  });
}

late FakeGroupService sv;

/// Tạo provider đã đăng nhập và nhận xong dữ liệu
GroupProvider dangNhap([String uid = 'u1']) {
  sv = FakeGroupService()..uid = uid;
  return GroupProvider(service: sv, uidChanges: Stream.value(uid),
    timeout: const Duration(milliseconds: 50));
}
Future<GroupProvider> sanSang([String uid = 'u1']) async {
  final p = dangNhap(uid);
  await pumpEventQueue();
  return p;
}

Widget app(Widget home, [GroupProvider? p]) => ChangeNotifierProvider.value(
  value: p ?? dangNhap(),
  child: MaterialApp(theme: AppTheme.light, home: home),
);

Future<void> mo(WidgetTester t, Widget home, [GroupProvider? p]) async {
  await t.pumpWidget(app(home, p));
  await t.pumpAndSettle();
}

Future<String?> them(GroupProvider p, String g) => p.addExpense(
  groupId: g, title: 'Mua gạo', amount: 200000, category: 'Ăn uống',
  paidBy: 'u1', date: DateTime(2026, 11, 20));

void main() {
  group('Nghiệp vụ', () {
    test('NV01 tổng chi chỉ cộng khoản đã duyệt', () async {
      final g = (await sanSang()).getGroup('g1')!;
      expect(g.totalApproved, 650000);
      expect(g.pendingCount, 2);
    });
    test('NV02 trưởng nhóm thêm khoản chi thì tự động duyệt', () async {
      final p = await sanSang();
      expect(await them(p, 'g1'), isNull);
      await pumpEventQueue();
      expect(p.getGroup('g1')!.totalApproved, 850000);
    });
    test('NV03 thành viên thêm khoản chi thì chờ duyệt', () async {
      final p = await sanSang();
      await them(p, 'g2');
      await pumpEventQueue();
      expect(p.getGroup('g2')!.expenses.first.status, ExpenseStatus.pending);
      expect(p.getGroup('g2')!.totalApproved, 2400000);
    });
    test('NV04 duyệt khoản chi làm tăng tổng chi', () async {
      final p = await sanSang();
      await p.approveExpense('g1', 'e2');
      await pumpEventQueue();
      expect(p.getGroup('g1')!.totalApproved, 970000);
      expect(p.getGroup('g1')!.pendingCount, 1);
    });
    test('NV05 từ chối khoản chi có lưu lý do', () async {
      final p = await sanSang();
      await p.rejectExpense('g1', 'e3', 'Trùng khoản');
      await pumpEventQueue();
      final e = p.getGroup('g1')!.expenses.firstWhere((e) => e.id == 'e3');
      expect(e.status, ExpenseStatus.rejected);
      expect(e.rejectReason, 'Trùng khoản');
      expect(p.getGroup('g1')!.totalApproved, 650000);
    });
    test('NV06 nhóm không tồn tại hoặc khoản đã xử lý thì báo lỗi', () async {
      final p = await sanSang();
      expect(await them(p, 'khong_co'), isNotNull);
      expect(await p.approveExpense('g1', 'e1'), 'Khoản chi không còn chờ duyệt');
    });
    test('NV07 thông báo cho giao diện khi dữ liệu đổi', () async {
      final p = await sanSang();
      var n = 0;
      p.addListener(() => n++);
      await them(p, 'g1');
      await pumpEventQueue();
      expect(n, greaterThan(0));
    });
    test('NV08 tạo nhóm thì người tạo là trưởng nhóm', () async {
      final p = await sanSang();
      expect(await p.createGroup(name: 'Lớp THMT', monthlyBudget: 500000), isNull);
      await pumpEventQueue();
      expect(p.myRoleIn(p.getGroup('n')!), GroupRole.owner);
    });
    test('NV09 tham gia bằng mã mời: đúng, sai, đã tham gia', () async {
      final p = await sanSang();
      expect(await p.joinByCode(' clb234 '), isNull);
      await pumpEventQueue();
      expect(p.myRoleIn(p.getGroup('g3')!), GroupRole.member);
      expect(await p.joinByCode('SAIROI'), 'Mã mời không tồn tại');
      expect(await p.joinByCode('CLB234'), 'Bạn đã ở trong nhóm này rồi');
    });
  });
  group('Đồng bộ', () {
    test('DB01 hai người dùng thấy cùng dữ liệu', () async {
      final a = await sanSang();
      final b = GroupProvider(service: sv, uidChanges: Stream.value('u1'));
      await pumpEventQueue();
      await them(a, 'g1');
      await pumpEventQueue();
      expect(b.getGroup('g1')!.totalApproved, 850000);
    });
    test('DB02 đăng xuất thì xóa dữ liệu, đăng nhập lại theo tài khoản mới', () async {
      sv = FakeGroupService();
      final auth = StreamController<String?>();
      final p = GroupProvider(service: sv, uidChanges: auth.stream);
      auth.add('u1');
      await pumpEventQueue();
      expect(p.groups.length, 2);
      auth.add(null);
      await pumpEventQueue();
      expect(p.groups, isEmpty);
      sv.uid = 'u5';
      auth.add('u5');
      await pumpEventQueue();
      expect(p.groups.single.id, 'g2');
      expect(p.currentUserId, 'u5');
    });
    test('DB03 lỗi máy chủ được báo bằng tiếng Việt', () async {
      final p = await sanSang();
      sv.failWith = FirebaseException(plugin: 'x', code: 'permission-denied');
      expect(await them(p, 'g1'), 'Bạn không có quyền truy cập dữ liệu này');
    });
    test('DB04 ghi khi mất mạng không treo ứng dụng', () async {
      final p = await sanSang();
      sv.hang = true;
      expect(await them(p, 'g1'), isNull);
    });
  });
  group('Phân quyền', () {
    test('PQ01 duyệt, mời, xuất báo cáo: trưởng nhóm và thủ quỹ', () {
      for (final f in [PermissionHelper.canApproveExpense,
        PermissionHelper.canInviteMember, PermissionHelper.canExportReport]) {
        expect(GroupRole.values.map(f), [true, true, false]);
      }
    });
    test('PQ02 quản lý thành viên, xóa nhóm: chỉ trưởng nhóm', () {
      for (final f in [PermissionHelper.canManageMembers,
        PermissionHelper.canDeleteGroup]) {
        expect(GroupRole.values.map(f), [true, false, false]);
      }
    });
  });
  group('Phân quyền khi ghi', () {
    test('PQ03 thành viên không duyệt, từ chối được', () async {
      final p = await sanSang('u3');
      expect(await p.approveExpense('g1', 'e2'), contains('không có quyền'));
      expect(await p.rejectExpense('g1', 'e2', 'x'), contains('không có quyền'));
    });
    test('PQ04 chỉ trưởng nhóm đổi vai trò, không đổi trưởng nhóm', () async {
      final m = await sanSang('u2');
      expect(await m.changeRole('g1', 'u3', GroupRole.manager), contains('không có quyền'));
      final p = await sanSang();
      expect(await p.changeRole('g1', 'u1', GroupRole.member), isNotNull);
      expect(await p.changeRole('g1', 'u3', GroupRole.manager), isNull);
      await pumpEventQueue();
      expect(p.getGroup('g1')!.roleOf('u3'), GroupRole.manager);
    });
  });
  group('Mô hình dữ liệu và tiện ích', () {
    test('DL01 Expense.fromMap đọc đủ trường', () {
      final e = Expense.fromMap('x', {'title': 'A', 'amount': 5000,
        'category': 'Khác', 'paidBy': 'u1', 'status': 'approved',
        'date': Timestamp.fromDate(DateTime(2026, 11, 3))});
      expect(e.amount, 5000.0);
      expect(e.status, ExpenseStatus.approved);
      expect(e.date, DateTime(2026, 11, 3));
    });
    test('DL02 Expense.fromMap dùng giá trị mặc định khi thiếu trường', () {
      final e = Expense.fromMap('x', {'status': 'la'});
      expect(e.title, '');
      expect(e.amount, 0);
      expect(e.category, 'Khác');
      expect(e.status, ExpenseStatus.pending);
    });
    test('DL03 GroupMember chuyển đổi hai chiều', () {
      final m = GroupMember(userId: 'u', name: 'Lan', role: GroupRole.manager);
      final m2 = GroupMember.fromMap('u', m.toMap());
      expect([m2.name, m2.role], ['Lan', GroupRole.manager]);
    });
    test('DL04 định dạng tiền và ngày', () {
      expect(FormatHelper.money(1250000), '1.250.000đ');
      expect(FormatHelper.date(DateTime(2026, 11, 3)), '03/11/2026');
    });
    test('DL06 đọc số tiền', () {
      expect(AmountParser.parse('150.000'), 150000);
      expect(AmountParser.parse(' 5000 '), 5000);
      for (final s in ['NaN', '1e5', '12.5', '-5', '']) {
        expect(AmountParser.parse(s), isNull);
      }
    });
    test('DL05 dịch mã lỗi Firebase sang tiếng Việt', () {
      String f(String c) => AuthService.errorMessage(FirebaseAuthException(code: c));
      expect(f('email-already-in-use'), 'Email này đã được đăng ký');
      expect(f('invalid-credential'), 'Sai email hoặc mật khẩu');
      expect(f('network-request-failed'), 'Lỗi kết nối mạng');
    });
  });
  group('Giao diện', () {
    testWidgets('GD01 đăng nhập báo lỗi khi bỏ trống', (t) async {
      await mo(t, const LoginScreen());
      await t.tap(find.text('Đăng nhập'));
      await t.pump();
      expect(find.text('Vui lòng nhập email'), findsOneWidget);
      expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);
    });
    testWidgets('GD02 đăng ký báo lỗi email sai, mật khẩu ngắn, không khớp', (t) async {
      await mo(t, const RegisterScreen());
      final f = find.byType(TextFormField);
      await t.enterText(f.at(0), 'Tân');
      await t.enterText(f.at(1), 'abc');
      await t.enterText(f.at(2), '123');
      await t.enterText(f.at(3), '1234');
      await t.tap(find.widgetWithText(ElevatedButton, 'Đăng ký'));
      await t.pump();
      expect(find.text('Email không hợp lệ'), findsOneWidget);
      expect(find.text('Mật khẩu tối thiểu 6 ký tự'), findsOneWidget);
      expect(find.text('Mật khẩu không khớp'), findsOneWidget);
    });
    testWidgets('GD03 trang chủ liệt kê nhóm và số khoản chờ duyệt', (t) async {
      await mo(t, const HomeScreen());
      expect(find.text('Phòng trọ 301'), findsOneWidget);
      expect(find.text('Du lịch Đà Lạt'), findsOneWidget);
      expect(find.text('2 chờ duyệt'), findsOneWidget);
    });
    testWidgets('GD04 trưởng nhóm thấy nút Duyệt, bấm thì đổi trạng thái', (t) async {
      final p = dangNhap();
      await mo(t, const GroupDetailScreen(groupId: 'g1'), p);
      expect(find.text('Duyệt'), findsWidgets);
      await t.tap(find.text('Duyệt').first);
      await t.pumpAndSettle();
      expect(p.getGroup('g1')!.pendingCount, 1);
    });
    testWidgets('GD05 thành viên không thấy nút Duyệt và mã mời', (t) async {
      final p = dangNhap();
      await mo(t, const GroupDetailScreen(groupId: 'g2'), p);
      await them(p, 'g2');
      await t.pumpAndSettle();
      expect(find.text('Chờ duyệt'), findsOneWidget);
      expect(find.text('Duyệt'), findsNothing);
      await t.tap(find.text('Thành viên'));
      await t.pumpAndSettle();
      expect(find.text('Mã mời nhóm'), findsNothing);
    });
    testWidgets('GD06 từ chối mở hộp thoại nhập lý do', (t) async {
      final p = dangNhap();
      await mo(t, const GroupDetailScreen(groupId: 'g1'), p);
      await t.tap(find.text('Từ chối').first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Thiếu hóa đơn');
      await t.tap(find.text('Từ chối').last);
      await t.pumpAndSettle();
      expect(find.text('Lý do: Thiếu hóa đơn'), findsOneWidget);
    });
    testWidgets('GD07 thêm khoản chi kiểm tra số tiền', (t) async {
      t.view.physicalSize = const Size(800, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await mo(t, const AddExpenseScreen(groupId: 'g1'));
      await t.tap(find.text('Lưu khoản chi'));
      await t.pump();
      expect(find.text('Vui lòng nhập tên khoản chi'), findsOneWidget);
      expect(find.text('Vui lòng nhập số tiền'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), '0');
      await t.tap(find.text('Lưu khoản chi'));
      await t.pump();
      expect(find.text('Số tiền phải lớn hơn 0'), findsOneWidget);
    });
    testWidgets('GD08 thêm khoản chi hợp lệ, số tiền có dấu chấm', (t) async {
      t.view.physicalSize = const Size(800, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final p = dangNhap();
      await mo(t, const AddExpenseScreen(groupId: 'g1'), p);
      await t.enterText(find.byType(TextFormField).at(0), 'Mua gạo');
      await t.enterText(find.byType(TextFormField).at(1), '150.000');
      await t.tap(find.text('Lưu khoản chi'));
      await t.pumpAndSettle();
      expect(p.getGroup('g1')!.expenses.first.amount, 150000);
      expect(p.getGroup('g1')!.totalApproved, 800000);
    });
    testWidgets('GD09 tạo nhóm: kiểm tra tên, lưu thành công', (t) async {
      final p = dangNhap();
      await mo(t, const HomeScreen(), p);
      await t.tap(find.text('Tạo nhóm'));
      await t.pumpAndSettle();
      expect(find.byType(CreateGroupScreen), findsOneWidget);
      await t.tap(find.text('Lưu nhóm'));
      await t.pump();
      expect(find.text('Vui lòng nhập tên nhóm'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Lớp THMT');
      await t.tap(find.text('Lưu nhóm'));
      await t.pumpAndSettle();
      expect(find.text('Lớp THMT'), findsOneWidget);
    });
    testWidgets('GD10 tham gia nhóm từ trang chủ', (t) async {
      await mo(t, const HomeScreen());
      await t.tap(find.byTooltip('Tham gia nhóm'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'CLB234');
      await t.tap(find.text('Tham gia'));
      await t.pumpAndSettle();
      expect(find.text('Câu lạc bộ'), findsOneWidget);
    });
    testWidgets('GD11 trưởng nhóm đổi vai trò', (t) async {
      final p = dangNhap();
      await mo(t, const GroupDetailScreen(groupId: 'g1'), p);
      await t.tap(find.text('Thành viên'));
      await t.pumpAndSettle();
      await t.tap(find.byType(DropdownButton<GroupRole>).last);
      await t.pumpAndSettle();
      await t.tap(find.text('Thủ quỹ').last);
      await t.pumpAndSettle();
      expect(p.getGroup('g1')!.roleOf('u4'), GroupRole.manager);
    });
    testWidgets('GD12 từ chối bỏ trống lý do thì báo lỗi', (t) async {
      final p = dangNhap();
      await mo(t, const GroupDetailScreen(groupId: 'g1'), p);
      await t.tap(find.text('Từ chối').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Từ chối').last);
      await t.pumpAndSettle();
      expect(find.text('Vui lòng nhập lý do từ chối'), findsOneWidget);
      expect(p.getGroup('g1')!.pendingCount, 2);
    });
  });
}
