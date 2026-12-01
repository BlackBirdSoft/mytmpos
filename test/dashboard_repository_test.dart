import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_models.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';
import 'package:mytmpos/features/dashboard/data/pending_sales_repository.dart';
import 'package:mytmpos/features/dashboard/domain/dashboard_models.dart';

void main() {
  final now = DateTime(2026, 11, 30, 14);

  test(
    'summarizes only pending sales for the active account and location',
    () async {
      final storage = _MemorySecretStorage();
      final repository = PendingSalesRepository(
        storage: storage,
        clock: () => now,
      );
      final session = _session();

      await repository.enqueue(_sale('local-1', now, amount: 1250, units: 2));
      await repository.enqueue(
        _sale(
          'local-2',
          now.subtract(const Duration(days: 1)),
          amount: 700,
          units: 1,
        ),
      );
      await repository.enqueue(
        _sale('other-user', now, amount: 500, units: 1, userId: 18),
      );
      await repository.enqueue(
        _sale('other-location', now, amount: 400, units: 1, locationId: 10),
      );
      await repository.enqueue(
        _sale('other-business', now, amount: 300, units: 1, businessId: 5),
      );

      final summary = await repository.summarize(session, 9);

      expect(summary.pendingCount, 2);
      expect(summary.pendingAmount, 1950);
      expect(summary.pendingProductUnits, 3);
      expect(summary.todaySales, 1);
      expect(summary.todayAmount, 1250);
      expect(summary.pendingSales.first.id, 'local-1');
    },
  );

  test('a sale remains pending until explicitly confirmed by sync', () async {
    final repository = PendingSalesRepository(
      storage: _MemorySecretStorage(),
      clock: () => now,
    );

    await repository.enqueue(_sale('local-1', now));
    expect(await repository.hasUnsynchronizedOperations(), isTrue);

    await repository.markSynchronized('local-1');

    expect(await repository.hasUnsynchronizedOperations(), isFalse);
  });

  test(
    'updates synchronization errors without losing a pending sale',
    () async {
      final repository = PendingSalesRepository(
        storage: _MemorySecretStorage(),
        clock: () => now,
      );
      final sale = _sale('local-1', now);
      await repository.enqueue(sale);

      await repository.update(
        PendingSaleRecord(
          id: sale.id,
          userId: sale.userId,
          businessId: sale.businessId,
          locationId: sale.locationId,
          createdAt: sale.createdAt,
          amount: sale.amount,
          productUnits: sale.productUnits,
          currencyCode: sale.currencyCode,
          payload: sale.payload,
          syncError: 'Le total serveur a changé.',
        ),
      );

      final pending = await repository.loadPendingSales();
      expect(pending.single.syncError, 'Le total serveur a changé.');
      expect(pending.single.id, sale.id);
    },
  );

  test(
    'preserves the idempotency state of an interrupted submission',
    () async {
      final repository = PendingSalesRepository(
        storage: _MemorySecretStorage(),
        clock: () => now,
      );
      final sale = _sale('local-1', now);
      final payload = {
        ...sale.payload,
        'request_uuid': sale.id,
        'expected_total': sale.amount,
        'submission_may_have_completed': false,
      };
      await repository.enqueue(
        PendingSaleRecord(
          id: sale.id,
          userId: sale.userId,
          businessId: sale.businessId,
          locationId: sale.locationId,
          createdAt: sale.createdAt,
          amount: sale.amount,
          productUnits: sale.productUnits,
          currencyCode: sale.currencyCode,
          payload: payload,
        ),
      );

      await repository.update(
        PendingSaleRecord(
          id: sale.id,
          userId: sale.userId,
          businessId: sale.businessId,
          locationId: sale.locationId,
          createdAt: sale.createdAt,
          amount: sale.amount,
          productUnits: sale.productUnits,
          currencyCode: sale.currencyCode,
          payload: {...payload, 'submission_may_have_completed': true},
          syncError: 'Connexion interrompue.',
        ),
      );

      final restored = (await repository.loadPendingSales()).single;
      expect(restored.id, sale.id);
      expect(restored.payload['request_uuid'], sale.id);
      expect(restored.payload['expected_total'], sale.amount);
      expect(restored.payload['submission_may_have_completed'], isTrue);
    },
  );

  test('dashboard cache is isolated by user, business, and location', () async {
    final repository = PendingSalesRepository(
      storage: _MemorySecretStorage(),
      clock: () => now,
    );
    final session = _session();
    final snapshot = DashboardSnapshot.fromJson(_dashboardJson(now));

    await repository.saveSnapshot(session, 9, snapshot, now);

    expect((await repository.loadSnapshot(session, 9))?.snapshot.salesCount, 4);
    expect(await repository.loadSnapshot(_session(userId: 18), 9), isNull);
    expect(await repository.loadSnapshot(_session(businessId: 5), 9), isNull);
    expect(await repository.loadSnapshot(session, 10), isNull);
  });
}

PendingSaleRecord _sale(
  String id,
  DateTime createdAt, {
  double amount = 100,
  double units = 1,
  int userId = 17,
  int businessId = 4,
  int locationId = 9,
}) {
  return PendingSaleRecord(
    id: id,
    userId: userId,
    businessId: businessId,
    locationId: locationId,
    createdAt: createdAt,
    amount: amount,
    productUnits: units,
    currencyCode: 'XAF',
    payload: const {'lines': []},
  );
}

AuthSession _session({int userId = 17, int businessId = 4}) {
  return AuthSession(
    serverUrl: 'https://store.example.com',
    sessionId: 'session-id',
    deviceId: 8,
    deviceUuid: 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
    deviceName: 'MyTMPOS Android',
    devicePlatform: 'android',
    accessToken: List.filled(64, 'a').join(),
    refreshToken: List.filled(64, 'r').join(),
    accessExpiresAt: DateTime.utc(2026, 11, 30, 14, 15),
    refreshExpiresAt: DateTime.utc(2026, 12, 30, 14),
    lastValidatedAt: DateTime.utc(2026, 11, 30, 14),
    lastValidatedLocalAt: DateTime.utc(2026, 11, 30, 14),
    offlineGraceDays: 30,
    userId: userId,
    username: 'cashier',
    fullName: 'Camille Marchand',
    businessId: businessId,
    businessName: 'Boutique centrale',
    businessCurrencyCode: 'XAF',
    subscriptionActive: true,
    subscriptionExpiresAt: null,
    permissions: const ['dashboard.data', 'location.9'],
    locations: const [AuthLocation(id: 9, name: 'Boutique centre')],
    canManageBusinessDevices: false,
  );
}

Map<String, Object?> _dashboardJson(DateTime generatedAt) => {
  'generated_at': generatedAt.toIso8601String(),
  'business_date': '2026-11-30',
  'location': {'id': 9, 'name': 'Boutique centre'},
  'currency': {'code': 'XAF', 'symbol': 'FCFA'},
  'confirmed': {
    'sales_amount': 12500,
    'sales_count': 4,
    'sold_units': 7,
    'payments_received': 10000,
    'payments_by_method': [
      {'method': 'cash', 'amount': 10000},
    ],
    'recent_operations': [
      {
        'id': 15,
        'reference': 'INV-15',
        'occurred_at': generatedAt.toIso8601String(),
        'amount': 12500,
        'payment_status': 'partial',
      },
    ],
  },
  'cash_register': {
    'status': 'open',
    'opened_at': generatedAt.toIso8601String(),
  },
  'alerts': [],
};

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
