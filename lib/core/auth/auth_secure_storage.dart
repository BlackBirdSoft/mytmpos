import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_models.dart';

abstract interface class AuthSecretStorage {
  Future<String?> read(String key);

  Future<Map<String, String>> readAll();

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

class FlutterAuthSecretStorage implements AuthSecretStorage {
  FlutterAuthSecretStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on PlatformException catch (error) {
      throw AuthSessionStorageException(
        'Impossible de lire le stockage sécurisé.',
        cause: error,
      );
    }
  }

  @override
  Future<Map<String, String>> readAll() async {
    try {
      return await _storage.readAll();
    } on PlatformException catch (error) {
      throw AuthSessionStorageException(
        'Impossible de lire le stockage sécurisé.',
        cause: error,
      );
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } on PlatformException catch (error) {
      throw AuthSessionStorageException(
        'Impossible d’enregistrer le stockage sécurisé.',
        cause: error,
      );
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } on PlatformException catch (error) {
      throw AuthSessionStorageException(
        'Impossible d’effacer les secrets de session.',
        cause: error,
      );
    }
  }
}

class AuthSessionRepository {
  AuthSessionRepository({
    required this.storage,
    required this.serverUrl,
    List<int> Function(int length)? randomBytes,
  }) : _randomBytes = randomBytes ?? _secureRandomBytes;

  static const _sessionKey = 'mytmpos.auth.session.v1';
  static const _deviceKey = 'mytmpos.auth.device_uuid.v1';
  static const _workLocationKey = 'mytmpos.auth.work_location.v1';

  final AuthSecretStorage storage;
  final String serverUrl;
  final List<int> Function(int length) _randomBytes;

  Future<AuthSession?> loadSession() async {
    final raw = await storage.read(_sessionKey);
    if (raw == null) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Saved session is not an object.');
      }
      final session = AuthSession.fromJson(decoded);
      if (session.serverUrl != serverUrl) {
        await clearSession();
        return null;
      }
      return session;
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'La session locale enregistrée est invalide.',
        cause: error,
      );
    }
  }

  Future<void> saveSession(AuthSession session) async {
    await storage.write(_sessionKey, jsonEncode(session.toJson()));
  }

  Future<void> clearSession() => storage.delete(_sessionKey);

  Future<AuthLocation?> loadWorkLocation(AuthSession session) async {
    final raw = await storage.read(_workLocationKey);
    if (raw == null) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['serverUrl'] is! String ||
          decoded['businessId'] is! int ||
          decoded['userId'] is! int ||
          decoded['locationId'] is! int) {
        throw const FormatException('Saved work location is invalid.');
      }

      if (decoded['serverUrl'] != session.serverUrl ||
          decoded['businessId'] != session.businessId ||
          decoded['userId'] != session.userId) {
        await clearWorkLocation();
        return null;
      }

      final locationId = decoded['locationId'] as int;
      for (final location in session.locations) {
        if (location.id == locationId) {
          return location;
        }
      }
      await clearWorkLocation();
      return null;
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'L’emplacement de travail enregistré est invalide.',
        cause: error,
      );
    }
  }

  Future<void> saveWorkLocation(AuthSession session, int locationId) async {
    if (!session.locations.any((location) => location.id == locationId)) {
      throw const AuthSessionStorageException(
        'Cet emplacement ne fait pas partie des emplacements autorisés.',
      );
    }
    await storage.write(
      _workLocationKey,
      jsonEncode({
        'serverUrl': session.serverUrl,
        'businessId': session.businessId,
        'userId': session.userId,
        'locationId': locationId,
      }),
    );
  }

  Future<void> clearWorkLocation() => storage.delete(_workLocationKey);

  Future<String> getOrCreateDeviceUuid() async {
    final saved = await storage.read(_deviceKey);
    if (saved != null) {
      if (!_isUuid(saved)) {
        throw const AuthSessionStorageException(
          'L’identifiant sécurisé de cet appareil est invalide.',
        );
      }
      return saved;
    }

    final bytes = _randomBytes(16);
    if (bytes.length != 16) {
      throw const AuthSessionStorageException(
        'Impossible de créer un identifiant sécurisé pour cet appareil.',
      );
    }
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final uuid =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
    await storage.write(_deviceKey, uuid);
    return uuid;
  }
}

enum PinVerification { accepted, rejected, locked, setupRequired }

class AuthPinService {
  AuthPinService({
    required this.storage,
    DateTime Function()? clock,
    List<int> Function(int length)? randomBytes,
  }) : _clock = clock ?? DateTime.now,
       _randomBytes = randomBytes ?? _secureRandomBytes;

  static const _pinKey = 'mytmpos.auth.pin.v1';
  static const _maxAttempts = 5;
  static const _lockDuration = Duration(minutes: 1);
  static final _keyDerivation = Pbkdf2.hmacSha256(
    iterations: 100000,
    bits: 256,
  );

  final AuthSecretStorage storage;
  final DateTime Function() _clock;
  final List<int> Function(int length) _randomBytes;

  Future<bool> hasPinForUser(int userId) async {
    final record = await _readRecord();
    return record != null && record['userId'] == userId;
  }

  Future<void> setPin({
    required int userId,
    required String pin,
    required bool biometricEnabled,
  }) async {
    if (!_isValidPin(pin)) {
      throw const FormatException('Le code PIN doit contenir 6 chiffres.');
    }
    final salt = _randomBytes(16);
    if (salt.length != 16) {
      throw const AuthSessionStorageException(
        'Impossible de sécuriser le code PIN sur cet appareil.',
      );
    }
    final hash = await _derive(pin, salt);
    await _writeRecord({
      'schemaVersion': 1,
      'userId': userId,
      'salt': base64UrlEncode(salt),
      'hash': base64UrlEncode(hash),
      'failedAttempts': 0,
      'lockedUntil': null,
      'biometricEnabled': biometricEnabled,
    });
  }

  Future<PinVerification> verifyPin({
    required int userId,
    required String pin,
  }) async {
    if (!_isValidPin(pin)) {
      throw const FormatException('Le code PIN doit contenir 6 chiffres.');
    }
    final record = await _readRecord();
    if (record == null || record['userId'] != userId) {
      return PinVerification.setupRequired;
    }

    final lockUntil = _dateValue(record['lockedUntil']);
    if (lockUntil != null && lockUntil.isAfter(_clock())) {
      return PinVerification.locked;
    }

    final salt = _decodeBytes(record['salt'], 'salt');
    final expectedHash = _decodeBytes(record['hash'], 'hash');
    final actualHash = await _derive(pin, salt);
    if (_constantTimeEquals(expectedHash, actualHash)) {
      record['failedAttempts'] = 0;
      record['lockedUntil'] = null;
      await _writeRecord(record);
      return PinVerification.accepted;
    }

    final failures = (record['failedAttempts'] as int) + 1;
    record['failedAttempts'] = failures >= _maxAttempts ? 0 : failures;
    record['lockedUntil'] = failures >= _maxAttempts
        ? _clock().add(_lockDuration).toIso8601String()
        : null;
    await _writeRecord(record);
    return failures >= _maxAttempts
        ? PinVerification.locked
        : PinVerification.rejected;
  }

  Future<bool> biometricEnabledForUser(int userId) async {
    final record = await _readRecord();
    return record != null &&
        record['userId'] == userId &&
        record['biometricEnabled'] == true;
  }

  Future<void> clear() => storage.delete(_pinKey);

  Future<Map<String, dynamic>?> _readRecord() async {
    final raw = await storage.read(_pinKey);
    if (raw == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['schemaVersion'] != 1 ||
          decoded['userId'] is! int ||
          decoded['salt'] is! String ||
          decoded['hash'] is! String ||
          decoded['failedAttempts'] is! int ||
          decoded['biometricEnabled'] is! bool) {
        throw const FormatException('Saved PIN record is invalid.');
      }
      return Map<String, dynamic>.from(decoded);
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'Le verrouillage local enregistré est invalide.',
        cause: error,
      );
    }
  }

  Future<void> _writeRecord(Map<String, dynamic> record) =>
      storage.write(_pinKey, jsonEncode(record));

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final key = await _keyDerivation.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    return key.extractBytes();
  }

  static List<int> _decodeBytes(Object? value, String field) {
    if (value is! String) {
      throw FormatException('The saved PIN $field is invalid.');
    }
    try {
      return base64Url.decode(base64Url.normalize(value));
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'Le verrouillage local enregistré est invalide.',
        cause: error,
      );
    }
  }

  static DateTime? _dateValue(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw const AuthSessionStorageException(
        'Le verrouillage local enregistré est invalide.',
      );
    }
    try {
      return DateTime.parse(value);
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'Le verrouillage local enregistré est invalide.',
        cause: error,
      );
    }
  }

  static bool _isValidPin(String pin) => RegExp(r'^\d{6}$').hasMatch(pin);

  static bool _constantTimeEquals(List<int> left, List<int> right) {
    if (left.length != right.length) {
      return false;
    }
    var difference = 0;
    for (var index = 0; index < left.length; index++) {
      difference |= left[index] ^ right[index];
    }
    return difference == 0;
  }
}

class AuthSessionStorageException implements Exception {
  const AuthSessionStorageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? message : '$message (${cause.runtimeType})';
}

bool _isUuid(String value) => RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
).hasMatch(value);

List<int> _secureRandomBytes(int length) {
  final random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}
