import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/budget_alerts.dart';
import '../tables/budgets.dart';

part 'budget_dao.g.dart';

@DriftAccessor(tables: [Budgets, BudgetAlerts])
class BudgetDao extends DatabaseAccessor<AppDatabase> with _$BudgetDaoMixin {
  BudgetDao(super.db);

  Future<List<Budget>> activeAll() {
    return (select(budgets)..where((b) => b.deletedAt.isNull())).get();
  }

  Future<List<Budget>> activeForMonth(DateTime month) {
    final key = budgetMonthKey(month);
    return (select(
      budgets,
    )..where((b) => b.deletedAt.isNull() & b.month.equals(key))).get();
  }

  Future<Budget?> byKey(String categoryId, DateTime month) {
    final key = budgetMonthKey(month);
    return (select(budgets)
          ..where((b) => b.categoryId.equals(categoryId) & b.month.equals(key)))
        .getSingleOrNull();
  }

  Future<void> upsertLocal({
    required String categoryId,
    required DateTime month,
    required int limitAmount,
    required DateTime now,
  }) async {
    final key = budgetMonthKey(month);
    final existing = await byKey(categoryId, key);
    if (existing == null) {
      await into(budgets).insert(
        BudgetsCompanion.insert(
          categoryId: categoryId,
          month: key,
          limitAmount: limitAmount,
          createdAt: now,
          updatedAt: now,
          syncStatus: const Value('pending'),
        ),
      );
      return;
    }
    await (update(budgets)
          ..where((b) => b.categoryId.equals(categoryId) & b.month.equals(key)))
        .write(
          BudgetsCompanion(
            limitAmount: Value(limitAmount),
            updatedAt: Value(now),
            deletedAt: const Value(null),
            syncStatus: const Value('pending'),
          ),
        );
  }

  Future<void> softDelete(String categoryId, DateTime month, DateTime now) {
    final key = budgetMonthKey(month);
    return (update(budgets)
          ..where((b) => b.categoryId.equals(categoryId) & b.month.equals(key)))
        .write(
          BudgetsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            syncStatus: const Value('pending'),
          ),
        );
  }

  Future<void> restore(Budget budget, DateTime now) {
    return into(budgets).insertOnConflictUpdate(
      BudgetsCompanion(
        categoryId: Value(budget.categoryId),
        month: Value(budgetMonthKey(budget.month)),
        limitAmount: Value(budget.limitAmount),
        createdAt: Value(budget.createdAt),
        updatedAt: Value(now),
        deletedAt: const Value(null),
        syncStatus: const Value('pending'),
      ),
    );
  }

  Future<List<Budget>> pending() {
    return (select(
      budgets,
    )..where((b) => b.syncStatus.equals('pending'))).get();
  }

  Future<void> markSynced(String categoryId, DateTime month) {
    final key = budgetMonthKey(month);
    return (update(budgets)
          ..where((b) => b.categoryId.equals(categoryId) & b.month.equals(key)))
        .write(const BudgetsCompanion(syncStatus: Value('synced')));
  }

  /// Terapkan baris server (hanya anggaran aktif) dan bersihkan baris lokal
  /// yang sudah synced tetapi sudah tidak ada di server (hapus dari perangkat
  /// lain). Baris pending lokal tidak ditimpa.
  Future<void> applyServerRows(List<BudgetsCompanion> rows) async {
    await transaction(() async {
      final incomingKeys = <String>{};
      for (final row in rows) {
        final categoryId = row.categoryId.value;
        final month = budgetMonthKey(row.month.value);
        incomingKeys.add(_key(categoryId, month));
        final existing = await byKey(categoryId, month);
        if (existing != null && existing.syncStatus == 'pending') continue;
        await into(budgets).insertOnConflictUpdate(
          BudgetsCompanion.insert(
            categoryId: categoryId,
            month: month,
            limitAmount: row.limitAmount.value,
            createdAt: row.createdAt.value,
            updatedAt: row.updatedAt.value,
            deletedAt: const Value(null),
            syncStatus: const Value('synced'),
          ),
        );
      }
      final localRows = await select(budgets).get();
      for (final row in localRows) {
        if (row.syncStatus == 'pending') continue;
        if (incomingKeys.contains(_key(row.categoryId, row.month))) continue;
        await (delete(budgets)..where(
              (b) =>
                  b.categoryId.equals(row.categoryId) &
                  b.month.equals(budgetMonthKey(row.month)),
            ))
            .go();
      }
    });
  }

  Future<Set<int>> alertedThresholds(String categoryId, DateTime month) async {
    final key = budgetMonthKey(month);
    final rows =
        await (select(budgetAlerts)..where(
              (a) => a.categoryId.equals(categoryId) & a.month.equals(key),
            ))
            .get();
    return rows.map((row) => row.threshold).toSet();
  }

  Future<void> markAlert(String categoryId, DateTime month, int threshold) {
    return into(budgetAlerts).insertOnConflictUpdate(
      BudgetAlertsCompanion.insert(
        categoryId: categoryId,
        month: budgetMonthKey(month),
        threshold: threshold,
      ),
    );
  }

  String _key(String categoryId, DateTime month) =>
      '$categoryId|${budgetMonthKey(month).millisecondsSinceEpoch}';
}
