import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum LockMode { none, biometric, pin }

class LockService {
  LockService({
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;

  static const _keyMode = 'cr_lock_mode';
  static const _keySalt = 'cr_pin_salt';
  static const _keyHash = 'cr_pin_hash';

  Future<bool> isBiometricAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final available = await _localAuth.getAvailableBiometrics();
      return available.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<LockMode> getEnrolledMode() async {
    final raw = await _storage.read(key: _keyMode);
    switch (raw) {
      case 'biometric':
        return LockMode.biometric;
      case 'pin':
        return LockMode.pin;
      default:
        return LockMode.none;
    }
  }

  Future<bool> enrollBiometric() async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'Enroll fingerprint to unlock CR Attendance',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (ok) {
        await _storage.write(key: _keyMode, value: 'biometric');
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Unlock CR Attendance session',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> enrollPin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError('PIN must be exactly 4 digits');
    }
    final salt = _randomSalt();
    final hash = _hashPin(pin, salt);
    await _storage.write(key: _keySalt, value: salt);
    await _storage.write(key: _keyHash, value: hash);
    await _storage.write(key: _keyMode, value: 'pin');
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _keySalt);
    final storedHash = await _storage.read(key: _keyHash);
    if (salt == null || storedHash == null) return false;
    return _hashPin(pin, salt) == storedHash;
  }

  Future<void> clearLock() async {
    await _storage.delete(key: _keyMode);
    await _storage.delete(key: _keySalt);
    await _storage.delete(key: _keyHash);
  }

  String _randomSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }
}
