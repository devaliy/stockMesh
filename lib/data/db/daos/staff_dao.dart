import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'staff_dao.g.dart';

/// Staff rows. PIN hashes sync to every device so login works offline.
@DriftAccessor(tables: [Staff])
class StaffDao extends DatabaseAccessor<AppDatabase> with _$StaffDaoMixin {
  StaffDao(super.db);

  Future<StaffData?> getByRef(String staffRef) =>
      (select(staff)..where((s) => s.staffRef.equals(staffRef)))
          .getSingleOrNull();

  Stream<StaffData?> watchByRef(String staffRef) =>
      (select(staff)..where((s) => s.staffRef.equals(staffRef)))
          .watchSingleOrNull();

  /// Staff that may log in: active and not deleted.
  Future<List<StaffData>> getActive() => (select(staff)
        ..where((s) => s.isActive.equals(true) & s.isDeleted.equals(false)))
      .get();

  /// Non-deleted staff (active or inactive) — Manage Users list.
  Stream<List<StaffData>> watchListed() => (select(staff)
        ..where((s) => s.isDeleted.equals(false))
        ..orderBy([(s) => OrderingTerm.asc(s.fullName)]))
      .watch();

  Future<List<StaffData>> getAll() => select(staff).get();

  Future<StaffData?> owner() => (select(staff)
        ..where((s) => s.role.equals('OWNER') & s.isDeleted.equals(false))
        ..limit(1))
      .getSingleOrNull();
}
