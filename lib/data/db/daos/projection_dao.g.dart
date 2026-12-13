// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'projection_dao.dart';

// ignore_for_file: type=lint
mixin _$ProjectionDaoMixin on DatabaseAccessor<AppDatabase> {
  $StockLevelsTable get stockLevels => attachedDatabase.stockLevels;
  ProjectionDaoManager get managers => ProjectionDaoManager(this);
}

class ProjectionDaoManager {
  final _$ProjectionDaoMixin _db;
  ProjectionDaoManager(this._db);
  $$StockLevelsTableTableManager get stockLevels =>
      $$StockLevelsTableTableManager(_db.attachedDatabase, _db.stockLevels);
}
