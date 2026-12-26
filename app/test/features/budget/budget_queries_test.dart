import 'package:catat/core/db/app_database.dart';
import 'package:catat/features/budget/budget_queries.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  final now = DateTime.utc(2026, 12, 10, 12);
  final december = DateTime(2026, 12, 1);
  final january = DateTime(2027, 1, 1);
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.categoryDao.upsertAll([
      CategoriesCompanion.insert(
        id: 'cat-makan',
        name: 'Makanan',
        sortOrder: const Value(10),
        createdAt: now,
        updatedAt: now,
        syncStatus: const Value('synced'),
      ),
      CategoriesCompanion.insert(
        id: 'cat-transport',
        name: 'Transportasi',
        sortOrder: const Value(20),
        createdAt: now,
        updatedAt: now,
        syncStatus: const Value('synced'),
      ),
      CategoriesCompanion.insert(
        id: 'cat-gaji',
        name: 'Gaji',
        kind: const Value('income'),
        sortOrder: const Value(30),
        createdAt: now,
        updatedAt: now,
        syncStatus: const Value('synced'),
      ),
    ]);
  });

  tearDown(() => db.close());

  Future<void> addTx({
    required String id,
    required String categoryId,
    required int amount,
    required DateTime occurredAt,
    String kind = 'expense',
    DateTime? deletedAt,
  }) {
    return db.transactionDao.insertTransaction(
      TransactionsCompanion.insert(
        id: id,
        clientId: 'client-$id',
        amount: amount,
        kind: Value(kind),
        categoryId: Value(categoryId),
        occurredAt: occurredAt,
        deletedAt: Value(deletedAt),
        createdAt: now,
        updatedAt: now,
        status: const Value('confirmed'),
        syncStatus: const Value('synced'),
      ),
    );
  }

  test('menghitung rasio 0.8 dan mengabaikan kategori/bulan lain', () async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );
    await addTx(
      id: 't1',
      categoryId: 'cat-makan',
      amount: 400000,
      occurredAt: DateTime.utc(2026, 12, 5, 12),
    );
    await addTx(
      id: 't2',
      categoryId: 'cat-transport',
      amount: 100000,
      occurredAt: DateTime.utc(2026, 12, 6, 12),
    );
    await addTx(
      id: 't3',
      categoryId: 'cat-makan',
      amount: 50000,
      occurredAt: DateTime.utc(2026, 12, 7, 12),
      deletedAt: now,
    );
    await addTx(
      id: 't4',
      categoryId: 'cat-makan',
      amount: 70000,
      occurredAt: DateTime.utc(2027, 1, 2, 12),
    );
    await addTx(
      id: 't5',
      categoryId: 'cat-makan',
      amount: 100000,
      kind: 'income',
      occurredAt: DateTime.utc(2026, 12, 8, 12),
    );

    final progress = await loadBudgetProgress(
      db,
      december,
      timezone: 'Asia/Jakarta',
    );

    expect(progress, hasLength(1));
    final makanan = progress.single;
    expect(makanan.categoryId, 'cat-makan');
    expect(makanan.categoryName, 'Makanan');
    expect(makanan.limit, 500000);
    expect(makanan.spent, 400000);
    expect(makanan.ratio, closeTo(0.8, 0.000001));
    expect(makanan.remaining, 100000);
  });

  test('budget kategori tanpa transaksi tetap tampil dengan spent 0', () async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-transport',
      month: december,
      limitAmount: 250000,
      now: now,
    );
    final progress = await loadBudgetProgress(
      db,
      december,
      timezone: 'Asia/Jakarta',
    );
    expect(progress, hasLength(1));
    expect(progress.single.spent, 0);
    expect(progress.single.ratio, 0);
  });

  test(
    'bulan berbeda tidak tercampur dan kategori terhapus disembunyikan',
    () async {
      await db.budgetDao.upsertLocal(
        categoryId: 'cat-makan',
        month: december,
        limitAmount: 500000,
        now: now,
      );
      await db.budgetDao.upsertLocal(
        categoryId: 'cat-makan',
        month: january,
        limitAmount: 300000,
        now: now,
      );
      await addTx(
        id: 't1',
        categoryId: 'cat-makan',
        amount: 150000,
        occurredAt: DateTime.utc(2027, 1, 4, 12),
      );
      final decemberRows = await loadBudgetProgress(
        db,
        december,
        timezone: 'Asia/Jakarta',
      );
      final januaryRows = await loadBudgetProgress(
        db,
        january,
        timezone: 'Asia/Jakarta',
      );
      expect(decemberRows.single.spent, 0);
      expect(januaryRows.single.spent, 150000);

      await db.categoryDao.softDelete('cat-makan', now);
      expect(
        await loadBudgetProgress(db, december, timezone: 'Asia/Jakarta'),
        isEmpty,
      );
    },
  );
}
