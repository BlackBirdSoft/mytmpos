import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';

abstract interface class AppSettingsRepository {
  Future<AppSettings> load();

  Future<void> save(AppSettings settings);

  Future<void> clear();

  Future<void> verifyReadable();
}

class SharedPreferencesAppSettingsRepository implements AppSettingsRepository {
  SharedPreferencesAppSettingsRepository({SharedPreferences? preferences})
    : _providedPreferences = preferences;

  static const _settingsKey = 'mytmpos.app_settings.v1';

  final SharedPreferences? _providedPreferences;

  Future<SharedPreferences> get _preferences async =>
      _providedPreferences ?? SharedPreferences.getInstance();

  @override
  Future<AppSettings> load() async {
    try {
      final raw = (await _preferences).getString(_settingsKey);
      if (raw == null) {
        return const AppSettings();
      }

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Saved settings are not an object.');
      }
      return AppSettings.fromJson(decoded);
    } on AppSettingsStorageException {
      rethrow;
    } on Exception catch (error) {
      throw AppSettingsStorageException(
        'Could not read MyTMPOS settings.',
        cause: error,
      );
    }
  }

  @override
  Future<void> save(AppSettings settings) async {
    try {
      final saved = await (await _preferences).setString(
        _settingsKey,
        jsonEncode(settings.toJson()),
      );
      if (!saved) {
        throw const AppSettingsStorageException(
          'The device did not confirm saving MyTMPOS settings.',
        );
      }
    } on AppSettingsStorageException {
      rethrow;
    } on Exception catch (error) {
      throw AppSettingsStorageException(
        'Could not save MyTMPOS settings.',
        cause: error,
      );
    }
  }

  @override
  Future<void> clear() async {
    try {
      final removed = await (await _preferences).remove(_settingsKey);
      if (!removed) {
        throw const AppSettingsStorageException(
          'The device did not confirm clearing MyTMPOS settings.',
        );
      }
    } on AppSettingsStorageException {
      rethrow;
    } on Exception catch (error) {
      throw AppSettingsStorageException(
        'Could not clear MyTMPOS settings.',
        cause: error,
      );
    }
  }

  @override
  Future<void> verifyReadable() async {
    await load();
  }
}

class AppSettingsStorageException implements Exception {
  const AppSettingsStorageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? message : '$message (${cause.runtimeType})';
}
