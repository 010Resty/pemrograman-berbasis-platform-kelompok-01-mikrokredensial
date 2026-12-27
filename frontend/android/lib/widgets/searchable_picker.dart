import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Pemilih item searchable ala dropdown web (paritas form tambah kursus
/// builder): tombol pemicu menampilkan label terpilih; mengetuknya
/// membuka bottom sheet berisi kolom cari + daftar yang terfilter
/// langsung saat mengetik. Mengembalikan item terpilih atau null bila
/// sheet ditutup tanpa memilih.
Future<T?> pickSearchable<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T item) labelOf,
  String Function(T item)? subtitleOf,
  required String Function(T item) valueOf,
  Object? selectedValue,
  String searchHint = 'Cari…',
  String emptyText = 'Tidak ada yang cocok.',
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _SearchablePickerSheet<T>(
      title: title,
      items: items,
      labelOf: labelOf,
      subtitleOf: subtitleOf,
      valueOf: valueOf,
      selectedValue: selectedValue,
      searchHint: searchHint,
      emptyText: emptyText,
    ),
  );
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  const _SearchablePickerSheet({
    required this.title,
    required this.items,
    required this.labelOf,
    required this.subtitleOf,
    required this.valueOf,
    required this.selectedValue,
    required this.searchHint,
    required this.emptyText,
  });

  final String title;
  final List<T> items;
  final String Function(T) labelOf;
  final String Function(T)? subtitleOf;
  final String Function(T) valueOf;
  final Object? selectedValue;
  final String searchHint;
  final String emptyText;

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<_SearchablePickerSheet<T>> {
  String _query = '';

  List<T> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.items;
    return widget.items.where((it) {
      final label = widget.labelOf(it).toLowerCase();
      final sub = (widget.subtitleOf?.call(it) ?? '').toLowerCase();
      return label.contains(q) || sub.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
              child: Text(widget.title, style: AppText.section),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(widget.emptyText, style: AppText.caption),
                      ),
                    )
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final it = rows[i];
                        final selected =
                            widget.selectedValue != null &&
                                widget.valueOf(it) ==
                                    widget.selectedValue.toString();
                        return ListTile(
                          leading: Icon(
                            selected
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: selected
                                ? AppColors.primary
                                : AppColors.muted,
                          ),
                          title: Text(widget.labelOf(it),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600)),
                          subtitle: widget.subtitleOf == null
                              ? null
                              : Text(widget.subtitleOf!(it),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                          onTap: () => Navigator.of(context).pop(it),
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
