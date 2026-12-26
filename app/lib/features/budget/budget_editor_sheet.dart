import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/spacing.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/primary_button.dart';
import 'budget_controller.dart';
import 'budget_queries.dart';

Future<void> showBudgetEditorSheet(
  BuildContext context, {
  required DateTime month,
  BudgetProgress? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (context) => GlassSheet(
      child: BudgetEditorSheet(month: month, existing: existing),
    ),
  );
}

class BudgetEditorSheet extends ConsumerStatefulWidget {
  const BudgetEditorSheet({super.key, required this.month, this.existing});

  final DateTime month;
  final BudgetProgress? existing;

  @override
  ConsumerState<BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends ConsumerState<BudgetEditorSheet> {
  final _amount = TextEditingController();
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _categoryId = existing.categoryId;
      _amount.text = _BudgetAmountFormatter.format(existing.limit);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final categoryId = _categoryId;
    if (categoryId == null) {
      setState(() => _error = 'Pilih kategori dulu.');
      return;
    }
    final limit = _BudgetAmountFormatter.parse(_amount.text);
    if (limit <= 0) {
      setState(() => _error = 'Nominal anggaran harus lebih dari 0.');
      return;
    }
    if (limit >= 100000000000) {
      setState(() => _error = 'Nominal anggaran terlalu besar.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(budgetControllerProvider)
          .save(
            categoryId: categoryId,
            month: widget.month,
            limitAmount: limit,
          );
      if (mounted) Navigator.of(context).pop();
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan anggaran. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = ref.watch(budgetCategoriesProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null
                          ? 'Tambah anggaran'
                          : 'Ubah anggaran',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                DateFormat('MMMM yyyy', 'id_ID').format(widget.month),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              categories.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, stack) => Text(
                  'Gagal memuat kategori.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
                data: (all) {
                  final expense = all
                      .where((category) => category.kind == 'expense')
                      .toList();
                  if (expense.isEmpty) {
                    return Text(
                      'Belum ada kategori pengeluaran.',
                      style: theme.textTheme.bodySmall,
                    );
                  }
                  final selected =
                      expense.any((category) => category.id == _categoryId)
                      ? _categoryId
                      : null;
                  return DropdownButtonFormField<String>(
                    key: const ValueKey('budget-category'),
                    initialValue: selected,
                    dropdownColor: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: [
                      for (final category in expense)
                        DropdownMenuItem(
                          value: category.id,
                          child: Text(category.name),
                        ),
                    ],
                    onChanged: widget.existing != null || _saving
                        ? null
                        : (value) => setState(() => _categoryId = value),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const ValueKey('budget-limit'),
                controller: _amount,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  const _BudgetAmountFormatter(),
                  LengthLimitingTextInputFormatter(15),
                ],
                decoration: const InputDecoration(
                  labelText: 'Batas bulanan',
                  prefixText: 'Rp ',
                ),
                onSubmitted: (_) => _saving ? null : _save(),
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Simpan',
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetAmountFormatter extends TextInputFormatter {
  const _BudgetAmountFormatter();

  static final _format = NumberFormat.decimalPattern('id_ID');

  static String format(int value) => _format.format(value);

  static int parse(String text) {
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final value = parse(newValue.text);
    if (value == 0) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final formatted = format(value);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
