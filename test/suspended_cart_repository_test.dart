import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_models.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';
import 'package:mytmpos/features/pos/data/suspended_cart_repository.dart';

void main() {
  test(
    'suspended carts persist and are isolated by user and location',
    () async {
      final storage = _MemorySecretStorage();
      final repository = SuspendedCartRepository(storage: storage);
      final record = _record();

      await repository.save(record);

      final loaded = await repository.loadForScope(_session(), 9);
      expect(loaded.single.id, record.id);
      expect(loaded.single.payload, record.payload);
      expect(await repository.loadForScope(_session(userId: 18), 9), isEmpty);
      expect(await repository.loadForScope(_session(), 10), isEmpty);
    },
  );

  test('deleting a suspended cart leaves other local records intact', () async {
    final storage = _MemorySecretStorage();
    final repository = SuspendedCartRepository(storage: storage);
    final record = _record();
    await repository.save(record);

    await repository.delete(record.id);

    expect(await repository.loadForScope(_session(), 9), isEmpty);
  });

  test('tracks local drafts that still need server synchronization', () async {
    final repository = SuspendedCartRepository(storage: _MemorySecretStorage());
    final local = _record();
    final record = SuspendedCartRecord(
      id: local.id,
      userId: local.userId,
      businessId: local.businessId,
      locationId: local.locationId,
      createdAt: local.createdAt,
      updatedAt: local.updatedAt,
      productUnits: local.productUnits,
      estimatedTotal: local.estimatedTotal,
      payload: local.payload,
      serverTransactionId: 64,
      kind: 'quotation',
      needsServerSync: true,
    );

    await repository.save(record);

    expect(await repository.hasUnsynchronizedOperations(), isTrue);
    final loaded = await repository.loadForScope(_session(), 9);
    expect(loaded.single.serverTransactionId, 64);
    expect(loaded.single.kind, 'quotation');
    expect(loaded.single.needsServerSync, isTrue);
  });

  test('local business reset removes suspended carts', () async {
    final storage = _MemorySecretStorage();
    final repository = SuspendedCartRepository(storage: storage);
    await repository.save(_record());
    await storage.write('unrelated.key', 'keep');

    await repository.clearLocalBusinessData();

    expect(await repository.loadForScope(_session(), 9), isEmpty);
    expect(await storage.read('unrelated.key'), 'keep');
  });
}

SuspendedCartRecord _record() => SuspendedCartRecord(
  id: 'cart-1',
  userId: 17,
  businessId: 4,
  locationId: 9,
  createdAt: DateTime.utc(2026, 12, 1, 10),
  updatedAt: DateTime.utc(2026, 12, 1, 11),
  productUnits: 2,
  estimatedTotal: 1250,
  payload: const {'items': []},
);

AuthSession _session({int userId = 17}) => AuthSession(
  serverUrl: 'https://store.example.com',
  sessionId: 'session-id',
  deviceId: 8,
  deviceUuid: 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
  deviceName: 'MyTMPOS Android',
  devicePlatform: 'android',
  accessToken: List.filled(64, 'a').join(),
  refreshToken: List.filled(64, 'r').join(),
  accessExpiresAt: DateTime.utc(2026, 12, 1, 10, 15),
  refreshExpiresAt: DateTime.utc(2027, 1, 1, 10),
  lastValidatedAt: DateTime.utc(2026, 12, 1, 10),
  lastValidatedLocalAt: DateTime.utc(2026, 12, 1, 10),
  offlineGraceDays: 30,
  userId: userId,
  username: 'cashier',
  fullName: 'Camille Marchand',
  businessId: 4,
  businessName: 'Boutique centrale',
  businessCurrencyCode: 'XAF',
  subscriptionActive: true,
  subscriptionExpiresAt: null,
  permissions: const ['sell.create', 'location.9'],
  locations: const [AuthLocation(id: 9, name: 'Boutique centre')],
  canManageBusinessDevices: false,
);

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
