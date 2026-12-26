import 'package:catat/core/auth/llm_consent.dart';
import 'package:catat/core/auth/llm_consent_provider.dart';
import 'package:catat/core/db/app_database.dart';
import 'package:catat/core/sync/sync_providers.dart';
import 'package:catat/features/budget/budget_alert_controller.dart';
import 'package:catat/features/budget/budget_controller.dart';
import 'package:catat/features/capture/capture_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => now),
        budgetTimezoneProvider.overrideWithValue('Asia/Jakarta'),
      ],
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
    ]);
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: december,
      limitAmount: 500000,
      now: now,
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<Transaction> addTx({
    required String id,
    required int amount,
    String categoryId = 'cat-makan',
    String kind = 'expense',
    DateTime? occurredAt,
  }) async {
    await db.transactionDao.insertTransaction(
      TransactionsCompanion.insert(
        id: id,
        clientId: 'client-$id',
        amount: amount,
        kind: Value(kind),
        categoryId: Value(categoryId),
        occurredAt: occurredAt ?? DateTime.utc(2026, 12, 5, 12),
        createdAt: now,
        updatedAt: now,
        status: const Value('confirmed'),
        syncStatus: const Value('synced'),
      ),
    );
    return (await db.transactionDao.byId(id))!;
  }

  test('banner 80 dan 100 muncul sekali per bulan per kategori', () async {
    final controller = container.read(budgetAlertControllerProvider.notifier);

    final t1 = await addTx(id: 't1', amount: 400000);
    await controller.evaluateTransactions([t1]);
    var banner = container.read(budgetAlertControllerProvider);
    expect(banner?.threshold, 80);
    expect(banner?.message, 'Budget makanan tinggal 20%.');
    controller.dismiss();
    expect(container.read(budgetAlertControllerProvider), isNull);

    final t2 = await addTx(id: 't2', amount: 10000);
    await controller.evaluateTransactions([t2]);
    expect(container.read(budgetAlertControllerProvider), isNull);

    final t3 = await addTx(id: 't3', amount: 90000);
    await controller.evaluateTransactions([t3]);
    banner = container.read(budgetAlertControllerProvider);
    expect(banner?.threshold, 100);
    expect(banner?.message, 'Budget makanan sudah habis.');
    controller.dismiss();

    final t4 = await addTx(id: 't4', amount: 10000);
    await controller.evaluateTransactions([t4]);
    expect(container.read(budgetAlertControllerProvider), isNull);
  });

  test('kategori tanpa anggaran tidak memicu banner', () async {
    final controller = container.read(budgetAlertControllerProvider.notifier);
    final tx = await addTx(
      id: 'tr-1',
      amount: 900000,
      categoryId: 'cat-transport',
    );
    await controller.evaluateTransactions([tx]);
    expect(container.read(budgetAlertControllerProvider), isNull);
  });

  test('bulan baru mengizinkan banner lagi', () async {
    final controller = container.read(budgetAlertControllerProvider.notifier);
    final t1 = await addTx(id: 't1', amount: 400000);
    await controller.evaluateTransactions([t1]);
    expect(container.read(budgetAlertControllerProvider)?.threshold, 80);
    controller.dismiss();

    final january = DateTime(2027, 1, 1);
    await db.budgetDao.upsertLocal(
      categoryId: 'cat-makan',
      month: january,
      limitAmount: 300000,
      now: now,
    );
    final t2 = await addTx(
      id: 't2',
      amount: 240000,
      occurredAt: DateTime.utc(2027, 1, 5, 12),
    );
    await controller.evaluateTransactions([t2]);
    final banner = container.read(budgetAlertControllerProvider);
    expect(banner?.threshold, 80);
    expect(banner?.month.year, 2027);
    expect(banner?.month.month, 1);
    expect(banner?.message, 'Budget makanan tinggal 20%.');
  });

  testWidgets('banner tampil di layar Catat dan Lihat membuka Anggaran', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/capture',
      routes: [
        GoRoute(
          path: '/capture',
          builder: (context, state) => const Scaffold(body: CaptureScreen()),
        ),
        GoRoute(
          path: '/budgets',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('Halaman Anggaran'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          connectivityProvider.overrideWithValue(
            FakeConnectivity(online: false),
          ),
          uuidProvider.overrideWithValue(const Uuid()),
          clockProvider.overrideWithValue(() => now),
          llmConsentProvider.overrideWithValue(LlmConsent.granted),
          budgetTimezoneProvider.overrideWithValue('Asia/Jakarta'),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'makan 400rb');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Budget makanan tinggal 20%.'), findsOneWidget);
    await tester.tap(find.text('Lihat'));
    await tester.pumpAndSettle();
    expect(find.text('Halaman Anggaran'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
