import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/sync/sync_providers.dart';
import 'budget_controller.dart';
import 'budget_queries.dart';

class BudgetBanner {
  const BudgetBanner({
    required this.categoryId,
    required this.categoryName,
    required this.month,
    required this.threshold,
    required this.limit,
    required this.spent,
  });

  final String categoryId;
  final String categoryName;
  final DateTime month;
  final int threshold;
  final int limit;
  final int spent;

  String get message {
    final name = _lowerFirst(
      categoryName.trim().isEmpty ? 'kategori' : categoryName.trim(),
    );
    if (threshold >= 100) return 'Budget $name sudah habis.';
    final forLimit = limit <= 0 ? 0 : limit;
    if (forLimit <= 0) return 'Budget $name tinggal 0%.';
    final left = (((limit - spent) * 100) / forLimit).floor().clamp(0, 20);
    return 'Budget $name tinggal $left%.';
  }

  String _lowerFirst(String value) {
    return value[0].toLowerCase() + value.substring(1);
  }
}

class BudgetAlertController extends Notifier<BudgetBanner?> {
  @override
  BudgetBanner? build() => null;

  void dismiss() {
    state = null;
  }

  Future<void> evaluateTransactions(Iterable<Transaction> transactions) async {
    final rows = transactions
        .where(
          (row) =>
              row.kind == 'expense' &&
              row.deletedAt == null &&
              row.categoryId != null,
        )
        .toList();
    if (rows.isEmpty) return;

    final database = ref.read(databaseProvider);
    final activeBudgets = await database.budgetDao.activeAll();
    if (activeBudgets.isEmpty) return;

    final timezone = ref.read(budgetTimezoneProvider);
    final months = <DateTime>[];
    for (final row in rows) {
      final month = budgetMonthForInstant(row.occurredAt, timezone);
      if (!months.any(
        (item) => item.year == month.year && item.month == month.month,
      )) {
        months.add(month);
      }
    }

    BudgetBanner? best;
    for (final month in months) {
      final progress = await loadBudgetProgress(
        database,
        month,
        timezone: timezone,
      );
      final byCategory = {for (final item in progress) item.categoryId: item};
      for (final row in rows) {
        final rowMonth = budgetMonthForInstant(row.occurredAt, timezone);
        if (rowMonth.year != month.year || rowMonth.month != month.month) {
          continue;
        }
        final categoryId = row.categoryId;
        if (categoryId == null) continue;
        final item = byCategory[categoryId];
        if (item == null) continue;
        final ratio = item.ratio;
        final reached = ratio >= 1
            ? 100
            : ratio >= 0.8
            ? 80
            : 0;
        if (reached == 0) continue;
        final existing = await database.budgetDao.alertedThresholds(
          categoryId,
          month,
        );
        final toMark = <int>[];
        if (reached >= 80 && !existing.contains(80)) toMark.add(80);
        if (reached >= 100 && !existing.contains(100)) toMark.add(100);
        if (toMark.isEmpty) continue;
        for (final threshold in toMark) {
          await database.budgetDao.markAlert(categoryId, month, threshold);
        }
        final banner = BudgetBanner(
          categoryId: categoryId,
          categoryName: item.categoryName,
          month: month,
          threshold: reached,
          limit: item.limit,
          spent: item.spent,
        );
        if (best == null || banner.threshold >= best.threshold) best = banner;
      }
    }
    if (best != null) state = best;
  }
}

final budgetAlertControllerProvider =
    NotifierProvider<BudgetAlertController, BudgetBanner?>(
      BudgetAlertController.new,
    );
