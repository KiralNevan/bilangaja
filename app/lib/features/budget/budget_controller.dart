import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../core/auth/bootstrap_controller.dart';
import '../../core/db/app_database.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_providers.dart';
import 'budget_queries.dart';

class BudgetController {
  const BudgetController({
    required this.db,
    required this.sync,
    required this.clock,
    required this.analytics,
  });

  final AppDatabase db;
  final SyncEngine sync;
  final DateTime Function() clock;
  final Analytics analytics;

  Future<void> save({
    required String categoryId,
    required DateTime month,
    required int limitAmount,
  }) async {
    if (limitAmount <= 0) {
      throw const FormatException('Nominal anggaran harus lebih dari 0.');
    }
    if (limitAmount >= 100000000000) {
      throw const FormatException('Nominal anggaran terlalu besar.');
    }
    final categories = await db.categoryDao.all();
    final category = categories
        .where((item) => item.id == categoryId)
        .firstOrNull;
    if (category == null) {
      throw const FormatException('Kategori tidak ditemukan.');
    }
    if (category.kind != 'expense') {
      throw const FormatException('Anggaran hanya untuk kategori pengeluaran.');
    }
    final now = clock();
    await db.budgetDao.upsertLocal(
      categoryId: categoryId,
      month: month,
      limitAmount: limitAmount,
      now: now,
    );
    await analytics.capture(
      'budget_changed',
      properties: const {'action': 'save'},
    );
    unawaited(sync.pushBudgets());
  }

  Future<Budget?> delete(String categoryId, DateTime month) async {
    final existing = await db.budgetDao.byKey(categoryId, month);
    if (existing == null || existing.deletedAt != null) return null;
    final now = clock();
    await db.budgetDao.softDelete(categoryId, month, now);
    await analytics.capture(
      'budget_changed',
      properties: const {'action': 'delete'},
    );
    unawaited(sync.pushBudgets());
    return existing;
  }

  Future<void> undoDelete(Budget budget) async {
    await db.budgetDao.restore(budget, clock());
    await analytics.capture(
      'budget_changed',
      properties: const {'action': 'undo_delete'},
    );
    unawaited(sync.pushBudgets());
  }
}

final budgetControllerProvider = Provider<BudgetController>((ref) {
  return BudgetController(
    db: ref.watch(databaseProvider),
    sync: ref.watch(syncEngineProvider),
    clock: ref.watch(clockProvider),
    analytics: ref.watch(analyticsProvider),
  );
});

final budgetTimezoneProvider = Provider<String>((ref) {
  final data = ref.watch(bootstrapProvider).asData?.value;
  return data?.profile.timezone ?? 'Asia/Jakarta';
});

final budgetCategoriesProvider = StreamProvider.autoDispose<List<Category>>((
  ref,
) {
  return ref.watch(databaseProvider).categoryDao.watchAll();
});

class BudgetMonthController extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.read(clockProvider)();
    return currentBudgetMonth(now, ref.read(budgetTimezoneProvider));
  }

  void previous() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void next() {
    state = DateTime(state.year, state.month + 1, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }
}

final budgetMonthProvider = NotifierProvider<BudgetMonthController, DateTime>(
  BudgetMonthController.new,
);

final budgetProgressProvider = StreamProvider.autoDispose<List<BudgetProgress>>(
  (ref) {
    final database = ref.watch(databaseProvider);
    final month = ref.watch(budgetMonthProvider);
    final timezone = ref.watch(budgetTimezoneProvider);
    return watchBudgetProgress(database, month, timezone: timezone);
  },
);
