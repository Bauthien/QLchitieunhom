import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Thanh phân trang: ‹ 1 … 4 5 6 … 10 ›
class PaginationBar extends StatelessWidget {
  final int page;
  final int totalPages;
  final int? totalItems;
  final ValueChanged<int> onPageChanged;

  const PaginationBar({super.key, required this.page, required this.totalPages, required this.onPageChanged, this.totalItems});

  @override
  Widget build(BuildContext context) {
    if (totalPages <= 1) {
      return totalItems == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('$totalItems kết quả', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            );
    }
    final pages = _visiblePages();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _btn(icon: Icons.chevron_left_rounded, onTap: page > 1 ? () => onPageChanged(page - 1) : null),
              for (final p in pages)
                p == null
                    ? const SizedBox(width: 24, height: 38, child: Center(child: Text('…')))
                    : _btn(label: '$p', selected: p == page, onTap: () => onPageChanged(p)),
              _btn(icon: Icons.chevron_right_rounded, onTap: page < totalPages ? () => onPageChanged(page + 1) : null),
            ],
          ),
          if (totalItems != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Trang $page/$totalPages · $totalItems kết quả',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  List<int?> _visiblePages() {
    if (totalPages <= 7) return List.generate(totalPages, (i) => i + 1);
    final set = <int>{1, totalPages, page - 1, page, page + 1}.where((p) => p >= 1 && p <= totalPages).toList()..sort();
    final out = <int?>[];
    for (var i = 0; i < set.length; i++) {
      if (i > 0 && set[i] - set[i - 1] > 1) out.add(null);
      out.add(set[i]);
    }
    return out;
  }

  Widget _btn({String? label, IconData? icon, bool selected = false, VoidCallback? onTap}) {
    final disabled = onTap == null;
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: selected ? null : onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 20, color: disabled ? AppColors.textHint : AppColors.navy)
                : Text(label!,
                    style: TextStyle(fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.navy)),
          ),
        ),
      ),
    );
  }
}
