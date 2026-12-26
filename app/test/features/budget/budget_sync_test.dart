import 'package:catat/core/db/app_database.dart';
import 'package:catat/core/sync/sync_engine.dart';
import 'package:catat/core/sync/sync_models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);
  final december = DateTime.utc(2026, 12, 1);
  late AppDatabase db;
  late TestEdgeClient edge;
  late SyncEngine sync;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    edge = TestEdgeClient();
    sync = SyncEngine(
      db: db,
      api: edge,
      connectivity: FakeConnectivity(),
      clock: () => now,
    );
  });

  tearDown(() async {
    await sync.dispose();
    await db.close();
  });

  test('budget lokal pending dikirim lalu ditandai synced', () async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );

    expect(await db.budgetDao.pending(), hasLength(1));
    await sync.pushBudgets();

    expect(edge.pushedBudgets.single.categoryId, 'cat-makan');
    expect(edge.pushedBudgets.single.limitAmount, 500000);
    expect(edge.pushedBudgets.single.month, december);
    expect(await db.budgetDao.pending(), isEmpty);
  });

  test(
    'budget dari server masuk lokal dan pending lokal tidak ditimpa',
    () async {
      await db.budgetDao.upsertLocal(
        categoryId: 'cat-makan',
        month: december,
        limitAmount: 400000,
        now: now,
      );
      edge.budgets = [
        RemoteBudget(
          categoryId: 'cat-makan',
          month: december,
          limitAmount: 500000,
          createdAt: now,
          updatedAt: now,
        ),
        RemoteBudget(
          categoryId: 'cat-transport',
          month: december,
          limitAmount: 250000,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      await sync.pullBudgets();

      final pending = await db.budgetDao.byKey('cat-makan', december);
      expect(pending!.limitAmount, 400000);
      expect(pending.syncStatus, 'pending');
      final pulled = await db.budgetDao.byKey('cat-transport', december);
      expect(pulled!.limitAmount, 250000);
      expect(pulled.syncStatus, 'synced');
    },
  );

  test(
    'hapus budget mengirim DELETE dan pull menghapus baris yang hilang',
    () async {
      await db.budgetDao.upsertLocal(
        categoryId: 'cat-makan',
        month: december,
        limitAmount: 500000,
        now: now,
      );
      await sync.pushBudgets();
      expect(await db.budgetDao.activeAll(), hasLength(1));

      await db.budgetDao.softDelete('cat-makan', december, now);
      expect(await db.budgetDao.activeAll(), isEmpty);
      await sync.pushBudgets();

      expect(edge.deletedBudgets.single.categoryId, 'cat-makan');
      expect(edge.deletedBudgets.single.month, december);

      edge.budgets = const [];
      await sync.pullBudgets();
      expect(await db.budgetDao.byKey('cat-makan', december), isNull);
    },
  );

  test(
    'pull menghapus budget synced yang sudah dihapus perangkat lain',
    () async {
      edge.budgets = [
        RemoteBudget(
          categoryId: 'cat-makan',
          month: december,
          limitAmount: 500000,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      await sync.pullBudgets();
      expect(await db.budgetDao.activeAll(), hasLength(1));

      edge.budgets = const [];
      await sync.pullBudgets();
      expect(await db.budgetDao.activeAll(), isEmpty);
    },
  );
}
