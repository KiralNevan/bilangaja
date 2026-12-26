import 'package:drift/drift.dart';

/// Penanda banner anggaran yang sudah pernah tampil per kategori, bulan,
/// dan threshold (80/100).
class BudgetAlerts extends Table {
  TextColumn get categoryId => text()();
  DateTimeColumn get month => dateTime()();
  IntColumn get threshold => integer()();

  @override
  Set<Column> get primaryKey => {categoryId, month, threshold};
}
