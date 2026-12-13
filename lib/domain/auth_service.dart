import 'dart:math';

import '../core/result.dart';
import '../data/db/daos/app_state_dao.dart';
import '../data/db/database.dart';
import '../data/ref/ref_registry.dart';
import '../security/pin_hasher.dart';
import 'models/staff_role.dart';
import 'ref_service.dart';

/// Result of a login attempt.
sealed class LoginOutcome {
  const LoginOutcome();
}

class LoginSuccess extends LoginOutcome {
  const LoginSuccess(this.staff);
  final StaffData staff;
}

class LoginWrongPin extends LoginOutcome {
  const LoginWrongPin(this.attemptsLeft);
  final int attemptsLeft;
}

class LoginInactive extends LoginOutcome {
  const LoginInactive();
}

class LoginLocked extends LoginOutcome {
  const LoginLocked(this.until);
  final DateTime until;
}

/// Offline PIN login and PIN management (SRS §2.2, §2.4.3).
///
/// Lockout state lives in app_state so closing the app can't bypass it
/// (FR-LOGIN-09).
class AuthService {
  AuthService(this._db, this._refs, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final RefService _refs;
  final DateTime Function() _now;

  static const attemptsPerLock = 5;
  static const baseLock = Duration(seconds: 60);
  static const maxLock = Duration(minutes: 15);
  static const changePinLock = Duration(minutes: 15);

  /// Current device lockout end, if a lockout is in force.
  Future<DateTime?> lockedUntil() async {
    final ms = await _db.appStateDao.getInt(StateKeys.loginLockedUntil);
    if (ms == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(ms);
    return until.isAfter(_now()) ? until : null;
  }

  /// FR-LOGIN-04..10.
  Future<LoginOutcome> login(String pin) async {
    final locked = await lockedUntil();
    if (locked != null) return LoginLocked(locked);

    final all = await _db.staffDao.getAll();
    StaffData? match;
    for (final s in all) {
      if (PinHasher.verify(pin, s.pinHash)) {
        // Prefer an active account if (legacy) duplicates exist.
        if (match == null || (s.isActive && !s.isDeleted)) match = s;
      }
    }
    if (match != null && match.isActive && !match.isDeleted) {
      await _resetLockout();
      return LoginSuccess(match);
    }
    if (match != null) {
      // A real but deactivated PIN: tell them, don't count it as a guess.
      return const LoginInactive();
    }
    return _registerFailure();
  }

  Future<LoginOutcome> _registerFailure() async {
    final dao = _db.appStateDao;
    final failures = (await dao.getInt(StateKeys.loginFailures) ?? 0) + 1;
    if (failures < attemptsPerLock) {
      await dao.setInt(StateKeys.loginFailures, failures);
      return LoginWrongPin(attemptsPerLock - failures);
    }
    // 60 s, doubling per further set of 5 failures, capped at 15 min.
    final level = await dao.getInt(StateKeys.loginLockLevel) ?? 0;
    final seconds =
        min(baseLock.inSeconds * (1 << min(level, 10)), maxLock.inSeconds);
    final until = _now().add(Duration(seconds: seconds));
    await dao.setInt(StateKeys.loginFailures, 0);
    await dao.setInt(StateKeys.loginLockLevel, level + 1);
    await dao.setInt(StateKeys.loginLockedUntil, until.millisecondsSinceEpoch);
    return LoginLocked(until);
  }

  Future<void> _resetLockout() async {
    await _db.appStateDao.remove(StateKeys.loginFailures);
    await _db.appStateDao.remove(StateKeys.loginLockLevel);
    await _db.appStateDao.remove(StateKeys.loginLockedUntil);
  }

  /// True when [pin] already belongs to an active account (other than
  /// [exceptStaffRef]). PINs must be unique so login knows who you are.
  Future<bool> isPinTaken(String pin, {String? exceptStaffRef}) async {
    for (final s in await _db.staffDao.getActive()) {
      if (s.staffRef == exceptStaffRef) continue;
      if (PinHasher.verify(pin, s.pinHash)) return true;
    }
    return false;
  }

  // ------------------------------------------------------------ change PIN

  Future<DateTime?> changePinLockedUntil(String staffRef) async {
    final ms =
        await _db.appStateDao.getInt(StateKeys.changePinLockedUntil(staffRef));
    if (ms == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(ms);
    return until.isAfter(_now()) ? until : null;
  }

  /// Checks the Old PIN (FR-ACCOUNT-03/06). Returns null when correct, else
  /// an error message (lockout after 5 wrong tries).
  Future<String?> verifyOldPin(StaffData me, String oldPin) async {
    final locked = await changePinLockedUntil(me.staffRef);
    if (locked != null) return _lockMessage(locked);
    final fresh = await _db.staffDao.getByRef(me.staffRef) ?? me;
    if (PinHasher.verify(oldPin, fresh.pinHash)) {
      await _db.appStateDao.remove(StateKeys.changePinFailures(me.staffRef));
      return null;
    }
    final key = StateKeys.changePinFailures(me.staffRef);
    final failures = (await _db.appStateDao.getInt(key) ?? 0) + 1;
    if (failures >= attemptsPerLock) {
      final until = _now().add(changePinLock);
      await _db.appStateDao.remove(key);
      await _db.appStateDao.setInt(StateKeys.changePinLockedUntil(me.staffRef),
          until.millisecondsSinceEpoch);
      return _lockMessage(until);
    }
    await _db.appStateDao.setInt(key, failures);
    return 'Incorrect PIN. Please try again.';
  }

  String _lockMessage(DateTime until) {
    final mins = until.difference(_now()).inMinutes + 1;
    return 'Too many incorrect attempts. Try again in $mins min.';
  }

  /// Sets a new PIN for [target], authored by [actor] (self for Change PIN /
  /// PIN reset; Owner/Admin when resetting a staff member's PIN).
  Future<Result<void>> setPin({
    required StaffData target,
    required String newPin,
    required StaffData actor,
  }) async {
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      return const Err('PIN must be 4 digits.');
    }
    final fresh = await _db.staffDao.getByRef(target.staffRef) ?? target;
    if (PinHasher.verify(newPin, fresh.pinHash)) {
      return const Err('Choose a PIN different from your current one.');
    }
    if (await isPinTaken(newPin, exceptStaffRef: target.staffRef)) {
      return const Err('That PIN is already in use. Choose another.');
    }
    final row = fresh.toJson()..['pinHash'] = PinHasher.hash(newPin);
    return _refs.save(
      entity: RefEntityName.staff,
      id: target.staffRef,
      data: row,
      actor: actor.staffRef == target.staffRef ? fresh : actor,
    );
  }

  /// FR-PINRESET-16: after OTP verification the Owner's PIN is replaced.
  /// The Owner authors their own change.
  Future<Result<void>> resetOwnerPin(String newPin) async {
    final owner = await _db.staffDao.owner();
    if (owner == null) return const Err('No Owner account on this device.');
    return setPin(target: owner, newPin: newPin, actor: owner);
  }

  /// PIN check without login side effects (e.g. "is this the current
  /// Owner PIN?"). Used only after identity is verified.
  Future<bool> pinMatches(String staffRef, String pin) async {
    final s = await _db.staffDao.getByRef(staffRef);
    return s != null && PinHasher.verify(pin, s.pinHash);
  }

  static bool isOwner(StaffData s) => s.role == StaffRole.owner.wire;
}
