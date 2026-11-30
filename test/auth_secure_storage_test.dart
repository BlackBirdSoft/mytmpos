import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_models.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';

void main() {
  test('PIN setup hashes the code and limits repeated failures', () async {
    final storage = _MemorySecretStorage();
    final pinService = AuthPinService(storage: storage);

    await pinService.setPin(userId: 17, pin: '583104', biometricEnabled: false);

    final savedPin = storage.values['mytmpos.auth.pin.v1']!;
    expect(savedPin.contains('583104'), isFalse);
    expect(
      await pinService.verifyPin(userId: 17, pin: '583104'),
      PinVerification.accepted,
    );
    for (var attempt = 0; attempt < 4; attempt++) {
      expect(
        await pinService.verifyPin(userId: 17, pin: '111111'),
        PinVerification.rejected,
      );
    }
    expect(
      await pinService.verifyPin(userId: 17, pin: '111111'),
      PinVerification.locked,
    );
    expect(
      await pinService.verifyPin(userId: 17, pin: '583104'),
      PinVerification.locked,
    );
  });

  test(
    'clearing authentication leaves unrelated local data untouched',
    () async {
      final storage = _MemorySecretStorage()
        ..values['mytmpos.pending_sales'] = 'future-local-queue';
      final repository = AuthSessionRepository(
        storage: storage,
        serverUrl: 'https://store.example.com',
      );

      await repository.clearSession();

      expect(storage.values['mytmpos.pending_sales'], 'future-local-queue');
      expect(storage.values.containsKey('mytmpos.auth.session.v1'), isFalse);
    },
  );

  test('work location is scoped to the authorized user and business', () async {
    final storage = _MemorySecretStorage();
    final repository = AuthSessionRepository(
      storage: storage,
      serverUrl: 'https://store.example.com',
    );
    final session = _session();

    await repository.saveWorkLocation(session, 9);

    expect((await repository.loadWorkLocation(session))?.id, 9);
    await expectLater(
      repository.saveWorkLocation(session, 10),
      throwsA(isA<AuthSessionStorageException>()),
    );

    final otherUser = _session(userId: 18);
    expect(await repository.loadWorkLocation(otherUser), isNull);
    expect(
      storage.values.containsKey('mytmpos.auth.work_location.v1'),
      isFalse,
    );
  });

  test(
    'saved session keeps profile and company context for offline display',
    () {
      final session = _session();
      final restored = AuthSession.fromJson(session.toJson());

      expect(restored.userEmail, 'cashier@example.com');
      expect(restored.businessCurrencyCode, 'XAF');
      expect(restored.locations.single.name, 'Boutique centre');
    },
  );

  test('PIN must be six numeric digits', () async {
    final pinService = AuthPinService(storage: _MemorySecretStorage());

    await expectLater(
      pinService.setPin(userId: 17, pin: '12345a', biometricEnabled: false),
      throwsFormatException,
    );
  });
}

AuthSession _session({int userId = 17}) {
  final location = AuthLocation(id: 9, name: 'Boutique centre');
  final now = DateTime.utc(2025, 6, 1);
  return AuthSession(
    serverUrl: 'https://store.example.com',
    sessionId: 'session-id',
    deviceId: 8,
    deviceUuid: 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
    deviceName: 'MyTMPOS Android',
    devicePlatform: 'android',
    accessToken: 'a' * 64,
    refreshToken: 'r' * 64,
    accessExpiresAt: now.add(const Duration(minutes: 15)),
    refreshExpiresAt: now.add(const Duration(days: 30)),
    lastValidatedAt: now,
    lastValidatedLocalAt: now,
    offlineGraceDays: 30,
    userId: userId,
    username: 'cashier',
    fullName: 'Camille Marchand',
    userEmail: 'cashier@example.com',
    businessId: 4,
    businessName: 'Boutique centrale',
    businessCurrencyCode: 'XAF',
    subscriptionActive: true,
    subscriptionExpiresAt: null,
    permissions: const ['location.9'],
    locations: [location],
    canManageBusinessDevices: false,
  );
}

class _MemorySecretStorage implements AuthSecretStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<Map<String, String>> readAll() async => Map.from(values);

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}
