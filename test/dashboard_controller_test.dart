import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_api_service.dart';
import 'package:mytmpos/core/auth/auth_models.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';
import 'package:mytmpos/core/auth/auth_session_controller.dart';
import 'package:mytmpos/core/network/server_diagnostics.dart';
import 'package:mytmpos/features/dashboard/application/dashboard_controller.dart';
import 'package:mytmpos/features/dashboard/data/pending_sales_repository.dart';
import 'package:mytmpos/features/dashboard/domain/dashboard_models.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 14);

  test(
    'shows and caches the server-confirmed snapshot for the chosen location',
    () async {
      final storage = _MemorySecretStorage();
      final session = _session(now);
      final response = _dashboardJson(now);
      final authController = _authController(
        storage,
        session,
        now,
        _DashboardTransport([
          ApiHttpResponse(
            statusCode: 200,
            body: jsonEncode({'data': response}),
          ),
        ]),
      );
      final repository = PendingSalesRepository(
        storage: storage,
        clock: () => now,
      );
      final controller = DashboardController(
        authController: authController,
        localRepository: repository,
        clock: () => now,
      );

      await controller.load();

      expect(controller.connectionState, DashboardConnectionState.connected);
      expect(controller.serverSnapshot?.salesCount, 4);
      expect(controller.isShowingCachedData, isFalse);
      expect(
        (await repository.loadSnapshot(session, 9))?.snapshot.salesCount,
        4,
      );

      controller.dispose();
      authController.dispose();
    },
  );

  test(
    'uses the scoped confirmed cache when the network is unavailable',
    () async {
      final storage = _MemorySecretStorage();
      final session = _session(now);
      final repository = PendingSalesRepository(
        storage: storage,
        clock: () => now,
      );
      await repository.saveSnapshot(
        session,
        9,
        DashboardSnapshot.fromJson(_dashboardJson(now)),
        now.subtract(const Duration(minutes: 5)),
      );
      final authController = _authController(
        storage,
        session,
        now,
        _DashboardTransport([], offline: true),
      );
      final controller = DashboardController(
        authController: authController,
        localRepository: repository,
        clock: () => now,
      );

      await controller.load();

      expect(controller.connectionState, DashboardConnectionState.unavailable);
      expect(controller.isShowingCachedData, isTrue);
      expect(controller.visibleServerSnapshot?.salesCount, 4);
      expect(controller.lastSyncedAt, now.subtract(const Duration(minutes: 5)));

      controller.dispose();
      authController.dispose();
    },
  );

  test(
    'rejects a response for a different location instead of caching it',
    () async {
      final storage = _MemorySecretStorage();
      final session = _session(now);
      final response = _dashboardJson(now)
        ..['location'] = {'id': 10, 'name': 'Autre'};
      final authController = _authController(
        storage,
        session,
        now,
        _DashboardTransport([
          ApiHttpResponse(
            statusCode: 200,
            body: jsonEncode({'data': response}),
          ),
        ]),
      );
      final repository = PendingSalesRepository(
        storage: storage,
        clock: () => now,
      );
      final controller = DashboardController(
        authController: authController,
        localRepository: repository,
        clock: () => now,
      );

      await controller.load();

      expect(controller.connectionState, DashboardConnectionState.unavailable);
      expect(controller.serverSnapshot, isNull);
      expect(controller.visibleServerSnapshot, isNull);
      expect(controller.serverError, contains('autre emplacement'));
      expect(await repository.loadSnapshot(session, 9), isNull);

      controller.dispose();
      authController.dispose();
    },
  );
}

AuthSessionController _authController(
  _MemorySecretStorage storage,
  AuthSession session,
  DateTime now,
  _DashboardTransport transport,
) {
  final api = AuthApiService(
    serverUrl: session.serverUrl,
    transport: transport,
    clock: () => now,
  );
  final authController = AuthSessionController(
    api: api,
    repository: AuthSessionRepository(
      storage: storage,
      serverUrl: session.serverUrl,
    ),
    pinService: AuthPinService(storage: storage),
    clock: () => now,
  );
  authController.session = session;
  authController.selectedWorkLocation = session.locations.single;
  return authController;
}

AuthSession _session(DateTime now) => AuthSession(
  serverUrl: 'https://store.example.com',
  sessionId: 'session-id',
  deviceId: 8,
  deviceUuid: 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
  deviceName: 'MyTMPOS Android',
  devicePlatform: 'android',
  accessToken: List.filled(64, 'a').join(),
  refreshToken: List.filled(64, 'r').join(),
  accessExpiresAt: now.add(const Duration(hours: 1)),
  refreshExpiresAt: now.add(const Duration(days: 30)),
  lastValidatedAt: now,
  lastValidatedLocalAt: now,
  offlineGraceDays: 30,
  userId: 17,
  username: 'cashier',
  fullName: 'Camille Marchand',
  businessId: 4,
  businessName: 'Boutique centrale',
  businessCurrencyCode: 'XAF',
  subscriptionActive: true,
  subscriptionExpiresAt: null,
  permissions: const ['dashboard.data', 'location.9'],
  locations: const [AuthLocation(id: 9, name: 'Boutique centre')],
  canManageBusinessDevices: false,
);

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

class _DashboardTransport implements AuthHttpTransport {
  _DashboardTransport(this.responses, {this.offline = false});

  final List<ApiHttpResponse> responses;
  final bool offline;

  @override
  Future<ApiHttpResponse> send(
    Uri uri, {
    required String method,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    if (offline) {
      throw const SocketException('network unavailable');
    }
    return responses.removeAt(0);
  }

  @override
  void close() {}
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
