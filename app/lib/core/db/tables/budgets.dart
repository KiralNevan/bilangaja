import 'package:drift/drift.dart';

/// Normalisasi bulan anggaran ke tanggal 1 UTC untuk kunci lokal/server.
DateTime budgetMonthKey(DateTime month) =>
    DateTime.utc(month.year, month.month, 1);

/// Format tanggal 1 untuk kolom `date` PostgREST (`YYYY-MM-01`).
String budgetMonthDate(DateTime month) {
  final key = budgetMonthKey(month);
  final year = key.year.toString().padLeft(4, '0');
  final monthText = key.month.toString().padLeft(2, '0');
  return '$year-$monthText-01';
}

/// Anggaran bulanan per kategori. Soft delete lokal hanya untuk undo/sync;
/// server menyimpan baris aktif saja dan penghapusan dikirim sebagai DELETE.
class Budgets extends Table {
  TextColumn get categoryId => text()();
  DateTimeColumn get month => dateTime()();
  IntColumn get limitAmount => integer()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();

  @override
  Set<Column> get primaryKey => {categoryId, month};
}
