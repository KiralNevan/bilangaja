import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/colors.dart';
import '../../core/theme/spacing.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_banner.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/primary_button.dart';
import 'budget_controller.dart';
import 'budget_editor_sheet.dart';
import 'budget_queries.dart';

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(budgetMonthProvider);
    final progress = ref.watch(budgetProgressProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Anggaran')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('add-budget'),
        onPressed: () => showBudgetEditorSheet(context, month: month),
        icon: const Icon(Icons.add),
        label: const Text('Tambah anggaran'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: _MonthSelector(
              month: month,
              onPrevious: () =>
                  ref.read(budgetMonthProvider.notifier).previous(),
              onNext: () => ref.read(budgetMonthProvider.notifier).next(),
              onPick: () => _pickMonth(context, ref, month),
            ),
          ),
          Expanded(
            child: progress.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => ErrorBanner(
                message: 'Gagal memuat anggaran.',
                onRetry: () => ref.invalidate(budgetProgressProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.pie_chart_outline,
                    title: 'Belum ada anggaran',
                    message:
                        'Atur batas pengeluaran per kategori supaya '
                        'keuanganmu lebih terkendali.',
                    action: PrimaryButton(
                      label: 'Buat anggaran',
                      onPressed: () =>
                          showBudgetEditorSheet(context, month: month),
                    ),
                  );
                }
                return _BudgetList(items: items, month: month);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickMonth(
    BuildContext context,
    WidgetRef ref,
    DateTime current,
  ) async {
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (context) => _MonthPickerDialog(initial: current),
    );
    if (selected == null) return;
    ref.read(budgetMonthProvider.notifier).setMonth(selected);
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.month,
    required this.onPrevious,
    required this.onNext,
    required this.onPick,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Bulan sebelumnya',
        ),
        Expanded(
          child: InkWell(
            onTap: onPick,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('MMMM yyyy', 'id_ID').format(month),
                    style: theme.textTheme.titleMedium,
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Bulan berikutnya',
        ),
      ],
    );
  }
}

class _BudgetList extends ConsumerWidget {
  const _BudgetList({required this.items, required this.month});

  final List<BudgetProgress> items;
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalLimit = items.fold<int>(0, (sum, item) => sum + item.limit);
    final totalSpent = items.fold<int>(0, (sum, item) => sum + item.spent);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        _TotalBudgetCard(totalLimit: totalLimit, totalSpent: totalSpent),
        const SizedBox(height: AppSpacing.md),
        for (final item in items) ...[
          _BudgetCard(item: item, month: month),
          const SizedBox(height: AppSpacing.md),
        ],
        const SizedBox(height: 80),
      ],
    );
  }
}

class _TotalBudgetCard extends StatelessWidget {
  const _TotalBudgetCard({required this.totalLimit, required this.totalSpent});

  final int totalLimit;
  final int totalSpent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total anggaran',
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          MoneyText(totalLimit, style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Text(
                'Terpakai ',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              MoneyText(totalSpent, style: theme.textTheme.titleMedium),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.item, required this.month});

  final BudgetProgress item;
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = item.ratio >= 1
        ? scheme.error
        : item.ratio >= 0.8
        ? AppColors.peachDeep
        : AppColors.mintDeep;
    final percent = (item.ratio * 100).round();
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: () => showBudgetEditorSheet(
                  context,
                  month: month,
                  existing: item,
                ),
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Ubah anggaran',
              ),
              IconButton(
                onPressed: () => _delete(context, ref),
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Hapus anggaran',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Row(
              children: [
                Text(
                  'Terpakai ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                MoneyText(item.spent, style: theme.textTheme.bodyMedium),
                Text(
                  ' / ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                MoneyText(item.limit, style: theme.textTheme.bodyMedium),
                const Spacer(),
                Text(
                  '$percent%',
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: item.ratio.clamp(0, 1).toDouble(),
                minHeight: 10,
                backgroundColor: Colors.white.withValues(alpha: 0.42),
                color: color,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Text(
              item.remaining >= 0
                  ? 'Sisa ${MoneyText(item.remaining).formatted}'
                  : 'Lewat ${MoneyText(-item.remaining).formatted}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: item.remaining >= 0
                    ? scheme.onSurfaceVariant
                    : scheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(budgetControllerProvider);
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await controller.delete(item.categoryId, month);
    if (deleted == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Anggaran dihapus.'),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () => unawaited(controller.undoDelete(deleted)),
        ),
      ),
    );
  }
}

class _MonthPickerDialog extends StatefulWidget {
  const _MonthPickerDialog({required this.initial});

  final DateTime initial;

  @override
  State<_MonthPickerDialog> createState() => _MonthPickerDialogState();
}

class _MonthPickerDialogState extends State<_MonthPickerDialog> {
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = widget.initial.year;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Pilih bulan'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => setState(() => _year--),
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'Tahun sebelumnya',
                ),
                Text('$_year', style: theme.textTheme.titleMedium),
                IconButton(
                  onPressed: () => setState(() => _year++),
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'Tahun berikutnya',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.4,
              children: [
                for (var index = 1; index <= 12; index++)
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(DateTime(_year, index, 1)),
                    child: Text(
                      DateFormat('MMM', 'id_ID').format(DateTime(_year, index)),
                      style: _isSelected(index)
                          ? TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
      ],
    );
  }

  bool _isSelected(int month) {
    return widget.initial.year == _year && widget.initial.month == month;
  }
}
