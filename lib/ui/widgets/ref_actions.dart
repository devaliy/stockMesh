import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import 'common.dart';

/// Saves a reference row as the signed-in user, reporting the outcome.
/// Returns true on success. Every synced edit in the UI goes through here.
Future<bool> saveRef(
  BuildContext context,
  WidgetRef ref, {
  required String entity,
  required String id,
  required Map<String, dynamic> data,
  String? success,
}) async {
  final actor = ref.read(sessionProvider);
  if (actor == null) return false;
  final r = await ref
      .read(refServiceProvider)
      .save(entity: entity, id: id, data: data, actor: actor);
  if (!context.mounted) return r.isOk;
  return reportResult(context, r, success: success);
}

/// Saves one business setting (stored as JSON under [key]).
Future<bool> saveSetting(
  BuildContext context,
  WidgetRef ref,
  String key,
  Map<String, dynamic> value, {
  String? success,
}) =>
    saveRef(
      context,
      ref,
      entity: RefEntityName.setting,
      id: key,
      data: {
        'key': key,
        'value': jsonEncode(value),
        'refVersion': 0,
        'updatedAt': 0,
      },
      success: success,
    );

/// A fresh id for a new reference row.
String newRefId() => newId();
