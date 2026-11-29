import 'package:flutter/material.dart';

import '../member/friends/friends_screen.dart';
import '../member/groups/group_debts_screen.dart';
import '../member/groups/group_detail_screen.dart';
import '../member/groups/group_expenses_screen.dart';
import 'order_detail_screen.dart';

/// Trang tương ứng với link của thông báo: order:{id}, group:{id}, debts:{groupId}, expenses:{groupId}, friends[:requests].
/// Trả về null nếu link không mở được trang nào.
Widget? pageForLink(String? link, {bool isAdmin = false}) {
  final l = link ?? '';
  final id = int.tryParse(l.split(':').last);
  if (l.startsWith('friends')) return FriendsScreen(initialTab: l == 'friends:requests' ? 1 : 0);
  if (id == null) return null;
  if (l.startsWith('order:')) return OrderDetailScreen(orderId: id, isAdmin: isAdmin);
  if (l.startsWith('group:')) return GroupDetailScreen(groupId: id);
  if (l.startsWith('debts:')) return GroupDebtsScreen(groupId: id);
  if (l.startsWith('expenses:')) return GroupExpensesScreen(groupId: id);
  return null;
}
