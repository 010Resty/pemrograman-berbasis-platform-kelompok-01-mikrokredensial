import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/loading_button.dart';
import 'path_models.dart';

/// Satu opsi cabang siap tampil (sudah dipetakan halaman: judul course
/// entry + statusnya).
class BranchChoiceItem {
  const BranchChoiceItem({
    required this.option,
    required this.courseLabel,
    required this.courseStateText,
    required this.selected,
  });

  final PathOption option;
  final String courseLabel;
  final String courseStateText;
  final bool selected;
}

/// Section pilihan cabang per grup: peserta memilih (boleh lebih dari
/// satu) atau membatalkan pilihan. Aksi diteruskan ke halaman pemilik.
class BranchChoices extends StatelessWidget {
  const BranchChoices({
    super.key,
    required this.group,
    required this.items,
    required this.onPick,
    required this.onLeave,
    this.busyOptionId,
    this.canAct = true,
  });

  final PathGroup group;
  final List<BranchChoiceItem> items;
  final void Function(int optionId) onPick;
  final void Function(int optionId) onLeave;
  final int? busyOptionId;
  final bool canAct;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(group.title,
                style: AppText.section.copyWith(fontSize: 14)),
            if (group.description != null &&
                group.description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(group.description!, style: AppText.small),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text('Pilih salah satu atau beberapa — kamu boleh memilih lebih dari satu.',
                style: AppText.small),
            const SizedBox(height: AppSpacing.md),
            for (final item in items) ...[
              _optionTile(item),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }

  Widget _optionTile(BranchChoiceItem item) {
    final busy = busyOptionId == item.option.id;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: item.selected ? AppColors.primarySoft : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
            color: item.selected ? AppColors.primary : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                item.selected
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 20,
                color: item.selected ? AppColors.primary : AppColors.muted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.option.title,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(item.courseLabel, style: AppText.small),
                    Text(item.courseStateText, style: AppText.small),
                  ],
                ),
              ),
            ],
          ),
          if (canAct) ...[
            const SizedBox(height: AppSpacing.sm),
            if (item.selected)
              LoadingButton(
                label: 'Batalkan pilihan ini',
                icon: Icons.undo,
                loading: busy,
                loadingLabel: 'Membatalkan…',
                height: 48,
                onPressed: () => onLeave(item.option.id),
              )
            else
              LoadingButton(
                label: 'Pilih cabang ini',
                icon: Icons.check,
                loading: busy,
                loadingLabel: 'Memilih…',
                height: 48,
                onPressed: () => onPick(item.option.id),
              ),
          ],
        ],
      ),
    );
  }
}
