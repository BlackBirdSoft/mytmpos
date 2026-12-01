import 'dart:convert';

import '../../../app/app_settings_controller.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../domain/pos_models.dart';

class PosLocalRepository implements LocalBusinessDataResetCoordinator {
  const PosLocalRepository({required this.storage});

  final AuthSecretStorage storage;

  Future<PosConfiguration?> loadConfiguration({
    required AuthSession session,
    required int locationId,
  }) async {
    final raw = await storage.read(_key(session, locationId));
    if (raw == null) {
      return null;
    }

    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded['server_url'] != session.serverUrl ||
        decoded['user_id'] != session.userId ||
        decoded['business_id'] != session.businessId ||
        decoded['location_id'] != locationId ||
        decoded['configuration'] is! Map) {
      throw const AuthSessionStorageException(
        'Les paramètres locaux du point de vente sont invalides.',
      );
    }
    return PosConfiguration.fromJson(
      Map<String, dynamic>.from(decoded['configuration'] as Map),
    );
  }

  Future<void> saveConfiguration({
    required AuthSession session,
    required int locationId,
    required Map<String, dynamic> configuration,
  }) async {
    await storage.write(
      _key(session, locationId),
      jsonEncode({
        'server_url': session.serverUrl,
        'user_id': session.userId,
        'business_id': session.businessId,
        'location_id': locationId,
        'configuration': configuration,
      }),
    );
  }

  String _key(AuthSession session, int locationId) =>
      'mytmpos.pos.options.${session.businessId}.$locationId';

  @override
  Future<bool> hasUnsynchronizedOperations() async => false;

  @override
  Future<void> clearLocalBusinessData() async {
    final all = await storage.readAll();
    for (final key in all.keys.where(
      (key) => key.startsWith('mytmpos.pos.options.'),
    )) {
      await storage.delete(key);
    }
  }
}
