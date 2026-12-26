import 'package:drift/drift.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/db/app_database.dart';
import '../../core/db/tables/budgets.dart';

class BudgetProgress {
  BudgetProgress({
    required this.categoryId,
    required this.categoryName,
    required this.limit,
    required this.spent,
  }) : ratio = limit <= 0 ? 0 : spent / limit;

  final String categoryId;
  final String categoryName;
  final int limit;
  final int spent;
  final double ratio;

  int get remaining => limit - spent;
}

tz.Location _location(String timezone) {
  try {
    return tz.getLocation(timezone);
  } catch (_) {
    return tz.getLocation('Asia/Jakarta');
  }
}

/// Bulan kalender (tanggal 1) pada zona waktu user untuk [instant].
DateTime budgetMonthForInstant(DateTime instant, String timezone) {
  final local = tz.TZDateTime.from(instant, _location(timezone));
  return DateTime(local.year, local.month, 1);
}

DateTime currentBudgetMonth(DateTime now, String timezone) =>
    budgetMonthForInstant(now, timezone);

class _MonthRange {
  const _MonthRange({required this.startUtc, required this.endUtc});

  final DateTime startUtc;
  final DateTime endUtc;
}

_MonthRange _monthRange(DateTime month, String timezone) {
  final location = _location(timezone);
  final start = tz.TZDateTime(location, month.year, month.month, 1);
  final end = tz.TZDateTime(location, month.year, month.month + 1, 1);
  return _MonthRange(startUtc: start.toUtc(), endUtc: end.toUtc());
}

Selectable<QueryRow> _progressQuery(
  AppDatabase db,
  DateTime month,
  String timezone,
) {
  final range = _monthRange(month, timezone);
  return db.customSelect(
    '''
    SELECT b.category_id AS category_id,
      c.name AS category_name,
      b.limit_amount AS limit_amount,
      COALESCE((
        SELECT SUM(t.amount)
        FROM transactions t
        WHERE t.deleted_at IS NULL
          AND t.kind = 'expense'
          AND t.category_id = b.category_id
          AND t.occurred_at >= ?
          AND t.occurred_at < ?
      ), 0) AS spent
    FROM budgets b
    JOIN categories c ON c.id = b.category_id AND c.deleted_at IS NULL
    WHERE b.deleted_at IS NULL
      AND b.month = ?
    ORDER BY c.sort_order ASC, c.name ASC
    ''',
    variables: [
      Variable.withDateTime(range.startUtc),
      Variable.withDateTime(range.endUtc),
      Variable.withDateTime(budgetMonthKey(month)),
    ],
    readsFrom: {db.budgets, db.categories, db.transactions},
  );
}

List<BudgetProgress> _mapRows(List<QueryRow> rows) {
  return rows
      .map(
        (row) => BudgetProgress(
          categoryId: row.read<String>('category_id'),
          categoryName: row.read<String>('category_name'),
          limit: row.read<int>('limit_amount'),
          spent: row.read<int>('spent'),
        ),
      )
      .toList();
}

Future<List<BudgetProgress>> loadBudgetProgress(
  AppDatabase db,
  DateTime month, {
  String timezone = 'Asia/Jakarta',
}) async {
  final rows = await _progressQuery(db, month, timezone).get();
  return _mapRows(rows);
}

Stream<List<BudgetProgress>> watchBudgetProgress(
  AppDatabase db,
  DateTime month, {
  String timezone = 'Asia/Jakarta',
}) {
  return _progressQuery(db, month, timezone).watch().map(_mapRows);
}
