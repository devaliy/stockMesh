// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ref_outbox_dao.dart';

// ignore_for_file: type=lint
mixin _$RefOutboxDaoMixin on DatabaseAccessor<AppDatabase> {
  $RefOutboxTable get refOutbox => attachedDatabase.refOutbox;
  RefOutboxDaoManager get managers => RefOutboxDaoManager(this);
}

class RefOutboxDaoManager {
  final _$RefOutboxDaoMixin _db;
  RefOutboxDaoManager(this._db);
  $$RefOutboxTableTableManager get refOutbox =>
      $$RefOutboxTableTableManager(_db.attachedDatabase, _db.refOutbox);
}
