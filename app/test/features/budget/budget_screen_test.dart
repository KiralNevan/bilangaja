import 'package:catat/core/analytics/analytics.dart';
import 'package:catat/core/db/app_database.dart';
import 'package:catat/core/sync/sync_engine.dart';
import 'package:catat/core/sync/sync_providers.dart';
import 'package:catat/features/budget/budget_controller.dart';
import 'package:catat/features/budget/budget_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:uuid/uuid.dart';

import '../../helpers/fakes.dart';

void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    await initializeDateFormatting('id_ID');
  });

  final now = DateTime.utc(2026, 12, 10, 12);
  final december = DateTime(2026, 12, 1);
  late AppDatabase db;
  late SyncEngine sync;
  late RecordingAnalytics analytics;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    analytics = RecordingAnalytics();
    sync = SyncEngine(
      db: db,
      api: TestEdgeClient(),
      connectivity: FakeConnectivity(),
      clock: () => now,
    );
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

  tearDown(() async {
    await sync.dispose();
    await db.close();
  });

  Widget wrap() {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncEngineProvider.overrideWithValue(sync),
        analyticsProvider.overrideWithValue(analytics),
        clockProvider.overrideWithValue(() => now),
        uuidProvider.overrideWithValue(const Uuid()),
        budgetTimezoneProvider.overrideWithValue('Asia/Jakarta'),
      ],
      child: const MaterialApp(home: BudgetScreen()),
    );
  }

  Future<void> insertTx({
    required String id,
    required int amount,
    String categoryId = 'cat-makan',
    DateTime? occurredAt,
  }) {
    return db.transactionDao.insertTransaction(
      TransactionsCompanion.insert(
        id: id,
        clientId: 'client-$id',
        amount: amount,
        categoryId: Value(categoryId),
        occurredAt: occurredAt ?? DateTime.utc(2026, 12, 5, 12),
        createdAt: now,
        updatedAt: now,
        status: const Value('confirmed'),
        syncStatus: const Value('synced'),
      ),
    );
  }

  testWidgets('empty state lalu tambah anggaran', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('Desember 2026'), findsOneWidget);
    expect(find.text('Belum ada anggaran'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add-budget')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('budget-category')));
    await tester.pumpAndSettle();
    expect(find.text('Gaji'), findsNothing);
    await tester.tap(find.text('Makanan').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('budget-limit')),
      '500000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada anggaran'), findsNothing);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('Rp500.000'), findsWidgets);
    expect(find.text('0%'), findsOneWidget);

    final stored = await db.budgetDao.activeAll();
    expect(stored, hasLength(1));
    expect(stored.single.limitAmount, 500000);
    expect(stored.single.month.year, 2026);
    expect(stored.single.month.month, 12);
    expect(analytics.events.containsKey('budget_changed'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('progres berubah langsung setelah transaksi dan edit limit', (
    tester,
  ) async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);

    await insertTx(id: 't1', amount: 400000);
    await tester.pumpAndSettle();
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('Sisa Rp100.000'), findsOneWidget);

    await tester.tap(find.byTooltip('Ubah anggaran'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah anggaran'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('budget-limit')),
      '600000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('67%'), findsOneWidget);
    expect(find.text('Sisa Rp200.000'), findsOneWidget);
    final stored = await db.budgetDao.byKey('cat-makan', december);
    expect(stored!.limitAmount, 600000);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('hapus anggaran lalu urungkan', (tester) async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Hapus anggaran'));
    await tester.pumpAndSettle();
    expect(find.text('Anggaran dihapus.'), findsOneWidget);
    expect(find.text('Belum ada anggaran'), findsOneWidget);
    expect(await db.budgetDao.activeAll(), isEmpty);

    await tester.tap(find.text('Urungkan'));
    await tester.pumpAndSettle();
    expect(find.text('Makanan'), findsOneWidget);
    expect(await db.budgetDao.activeAll(), hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('pindah bulan dan pemilih bulan', (tester) async {
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('Makanan'), findsOneWidget);

    await tester.tap(find.byTooltip('Bulan berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('Januari 2027'), findsOneWidget);
    expect(find.text('Belum ada anggaran'), findsOneWidget);

    await tester.tap(find.byTooltip('Bulan sebelumnya'));
    await tester.pumpAndSettle();
    expect(find.text('Desember 2026'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);

    await tester.tap(find.text('Desember 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih bulan'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('nominal 0 ditolak di editor', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-budget')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('budget-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Makanan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Nominal anggaran harus lebih dari 0.'), findsOneWidget);
    expect(await db.budgetDao.activeAll(), isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
