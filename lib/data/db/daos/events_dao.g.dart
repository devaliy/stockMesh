// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'events_dao.dart';

// ignore_for_file: type=lint
mixin _$EventsDaoMixin on DatabaseAccessor<AppDatabase> {
  $StockEventsTable get stockEvents => attachedDatabase.stockEvents;
  EventsDaoManager get managers => EventsDaoManager(this);
}

class EventsDaoManager {
  final _$EventsDaoMixin _db;
  EventsDaoManager(this._db);
  $$StockEventsTableTableManager get stockEvents =>
      $$StockEventsTableTableManager(_db.attachedDatabase, _db.stockEvents);
}
