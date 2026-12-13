import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:stockmesh/data/db/database.dart';

/// Fresh in-memory database per test, with the schema the app ships.
/// sqlite3 3.x bundles SQLite through native assets, so no DLL setup.
/// Multi-node sync tests intentionally open several databases at once.
AppDatabase testDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.withExecutor(NativeDatabase.memory());
}

/// For widget tests: stream queries close synchronously, so no drift timer
/// outlives the widget tree under the tester's fake clock.
AppDatabase widgetTestDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.withExecutor(DatabaseConnection(
    NativeDatabase.memory(),
    closeStreamsSynchronously: true,
  ));
}
