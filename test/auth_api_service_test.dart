import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_api_service.dart';
import 'package:mytmpos/core/network/server_diagnostics.dart';

void main() {
  const deviceUuid = 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82';
  final fixedTime = DateTime.utc(2025, 6, 1, 12);

  test('sends TicketMarchand credentials and parses session context', () async {
    final transport = _FakeAuthTransport([
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _sessionResponse(fixedTime)}),
      ),
    ]);
    final service = AuthApiService(
      serverUrl: 'https://store.example.com/shop',
      transport: transport,
      clock: () => fixedTime,
    );

    final session = await service.login(
      username: 'cashier',
      password: 'secret',
      deviceUuid: deviceUuid,
      deviceName: 'MyTMPOS Android',
      platform: 'android',
    );

    expect(transport.requests.single.method, 'POST');
    expect(
      transport.requests.single.uri,
      Uri.parse('https://store.example.com/shop/api/mytmpos/auth/login'),
    );
    final body = jsonDecode(transport.requests.single.body!) as Map;
    expect(body['username'], 'cashier');
    expect(body['password'], 'secret');
    expect(body['device_uuid'], deviceUuid);
    expect(body.containsKey('business_id'), isFalse);
    expect(session.userId, 17);
    expect(session.userEmail, 'camille@example.com');
    expect(session.userPhone, '0123456789');
    expect(session.businessId, 4);
    expect(session.businessCurrencyCode, 'XAF');
    expect(session.businessTimeZone, 'Africa/Douala');
    expect(session.permissions, ['sell.create', 'location.9']);
    expect(session.locations.single.name, 'Boutique centre');
    expect(session.locations.single.code, 'CTR');
    expect(session.subscriptionActive, isTrue);
    expect(session.offlineGraceDays, 30);
    service.close();
  });

  test('never sends authentication credentials over public HTTP', () async {
    final transport = _FakeAuthTransport([]);
    final service = AuthApiService(
      serverUrl: 'http://store.example.com',
      transport: transport,
    );

    await expectLater(
      service.login(
        username: 'cashier',
        password: 'secret',
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS Android',
        platform: 'android',
      ),
      throwsA(isA<AuthTransportException>()),
    );
    expect(transport.requests, isEmpty);
    service.close();
  });

  test(
    'validates work-location selection with the authenticated server',
    () async {
      final transport = _FakeAuthTransport([
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': _sessionResponse(fixedTime)}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'data': {
              'location': {
                'id': 9,
                'name': 'Boutique centre',
                'code': 'CTR',
                'address': 'Centre-ville',
                'phone': '0123456789',
                'email': 'centre@example.com',
              },
            },
          }),
        ),
      ]);
      final service = AuthApiService(
        serverUrl: 'https://store.example.com',
        transport: transport,
        clock: () => fixedTime,
      );
      final session = await service.login(
        username: 'cashier',
        password: 'secret',
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS Android',
        platform: 'android',
      );

      final location = await service.selectWorkLocation(session, 9);

      expect(transport.requests.last.method, 'POST');
      expect(
        transport.requests.last.uri.path,
        '/api/mytmpos/auth/locations/select',
      );
      expect(
        transport.requests.last.headers['authorization'],
        'Bearer ${session.accessToken}',
      );
      expect(jsonDecode(transport.requests.last.body!)['location_id'], 9);
      expect(location.name, 'Boutique centre');
      expect(location.code, 'CTR');
      service.close();
    },
  );

  test('loads server-confirmed dashboard for the selected location', () async {
    final transport = _FakeAuthTransport([
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _sessionResponse(fixedTime)}),
      ),
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _dashboardResponse(fixedTime)}),
      ),
    ]);
    final service = AuthApiService(
      serverUrl: 'https://store.example.com',
      transport: transport,
      clock: () => fixedTime,
    );
    final session = await service.login(
      username: 'cashier',
      password: 'secret',
      deviceUuid: deviceUuid,
      deviceName: 'MyTMPOS Android',
      platform: 'android',
    );

    final data = await service.fetchDashboard(session, 9);

    expect(transport.requests.last.method, 'GET');
    expect(transport.requests.last.uri.path, '/api/mytmpos/dashboard');
    expect(transport.requests.last.uri.queryParameters['location_id'], '9');
    expect(
      transport.requests.last.headers['authorization'],
      'Bearer ${session.accessToken}',
    );
    expect(data['confirmed']['sales_count'], 4);
    service.close();
  });

  test(
    'loads catalog by authorized location, filters, and sync cursor',
    () async {
      final syncToken = fixedTime.toIso8601String();
      final transport = _FakeAuthTransport([
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': _sessionResponse(fixedTime)}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': _catalogResponse(syncToken)}),
        ),
      ]);
      final service = AuthApiService(
        serverUrl: 'https://store.example.com',
        transport: transport,
        clock: () => fixedTime,
      );
      final session = await service.login(
        username: 'cashier',
        password: 'secret',
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS Android',
        platform: 'android',
      );

      final data = await service.fetchCatalog(
        session,
        locationId: 9,
        search: 'café',
        searchBy: 'name',
        categoryId: 7,
        brandId: 3,
        page: 2,
        perPage: 25,
        updatedSince: syncToken,
      );

      expect(transport.requests.last.method, 'GET');
      expect(transport.requests.last.uri.path, '/api/mytmpos/catalog');
      expect(transport.requests.last.uri.queryParameters, {
        'location_id': '9',
        'search': 'café',
        'search_by': 'name',
        'category_id': '7',
        'brand_id': '3',
        'page': '2',
        'per_page': '25',
        'updated_since': syncToken,
      });
      expect(
        transport.requests.last.headers['authorization'],
        'Bearer ${session.accessToken}',
      );
      expect(data['meta']['has_more'], isFalse);
      service.close();
    },
  );

  test('omits empty optional catalog filters from the request', () async {
    final syncToken = fixedTime.toIso8601String();
    final transport = _FakeAuthTransport([
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _sessionResponse(fixedTime)}),
      ),
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _catalogResponse(syncToken)}),
      ),
    ]);
    final service = AuthApiService(
      serverUrl: 'https://store.example.com',
      transport: transport,
      clock: () => fixedTime,
    );
    final session = await service.login(
      username: 'cashier',
      password: 'secret',
      deviceUuid: deviceUuid,
      deviceName: 'MyTMPOS Android',
      platform: 'android',
    );

    await service.fetchCatalog(session, locationId: 9);

    expect(transport.requests.last.uri.queryParameters, {
      'location_id': '9',
      'search_by': 'any',
      'page': '1',
      'per_page': '30',
    });
    service.close();
  });

  test('quotes and submits POS sales using the authenticated API', () async {
    final sale = <String, Object?>{
      'location_id': 9,
      'items': [
        {'variation_id': 31, 'quantity': 2},
      ],
      'payments': [
        {'method': 'cash', 'amount': 100},
      ],
    };
    final quote = {
      'location_id': 9,
      'customer': {'id': 12, 'name': 'Client'},
      'items': [
        {
          'variation_id': 31,
          'name': 'Produit',
          'sku': 'SKU-31',
          'quantity': 2,
          'unit_price': 50,
          'unit_price_inc_tax': 50,
          'line_discount_type': null,
          'line_discount_amount': 0,
          'subtotal_ex_tax': 100,
          'promotion_id': null,
          'tax': 0,
          'total': 100,
        },
      ],
      'totals': {
        'subtotal': 100,
        'line_tax': 0,
        'discount': 0,
        'tax': 0,
        'shipping': 0,
        'additional_charges': 0,
        'final_total': 100,
      },
      'additional_charges': [],
      'currency': {'code': 'XAF', 'symbol': 'FCFA'},
      'generated_at': fixedTime.toIso8601String(),
    };
    final receipt = {
      'id': 52,
      'reference': 'INV-52',
      'occurred_at': fixedTime.toIso8601String(),
      'customer': {'id': 12, 'name': 'Client'},
      'items': quote['items'],
      'totals': quote['totals'],
      'paid': 100,
      'due': 0,
      'payment_status': 'paid',
      'payments': [
        {'method': 'cash', 'amount': 100},
      ],
      'currency': quote['currency'],
    };
    final transport = _FakeAuthTransport([
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _sessionResponse(fixedTime)}),
      ),
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({
          'data': {
            'location': {'id': 9, 'name': 'Boutique centre'},
            'currency': {'code': 'XAF', 'symbol': 'FCFA'},
            'customers': [],
            'default_customer_id': null,
            'taxes': [],
            'payment_methods': [],
            'permissions': {
              'edit_price': false,
              'edit_discount': false,
              'close_register': true,
            },
            'cash_register': {
              'status': 'open',
              'id': 42,
              'opened_at': fixedTime.toIso8601String(),
              'requires_single_register': false,
            },
            'subscription_active': true,
          },
        }),
      ),
      ApiHttpResponse(statusCode: 200, body: jsonEncode({'data': quote})),
      ApiHttpResponse(statusCode: 201, body: jsonEncode({'data': receipt})),
    ]);
    final service = AuthApiService(
      serverUrl: 'https://store.example.com',
      transport: transport,
      clock: () => fixedTime,
    );
    final session = await service.login(
      username: 'cashier',
      password: 'secret',
      deviceUuid: deviceUuid,
      deviceName: 'MyTMPOS Android',
      platform: 'android',
    );

    final options = await service.fetchPosOptions(session, 9);
    final quotedSale = await service.quotePosSale(session, {
      ...sale,
      'reserved_transaction_id': 64,
    });
    final submittedSale = await service.createPosSale(session, {
      ...sale,
      'request_uuid': 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
      'expected_total': 100,
    });

    expect(options['location']['id'], 9);
    expect(transport.requests[1].method, 'GET');
    expect(transport.requests[1].uri.path, '/api/mytmpos/pos/options');
    expect(transport.requests[1].uri.queryParameters['location_id'], '9');
    expect(quotedSale['totals']['final_total'], 100);
    expect(transport.requests[2].method, 'POST');
    expect(transport.requests[2].uri.path, '/api/mytmpos/pos/quote');
    expect(jsonDecode(transport.requests[2].body!)['items'][0]['quantity'], 2);
    expect(
      jsonDecode(transport.requests[2].body!)['reserved_transaction_id'],
      64,
    );
    expect(submittedSale['reference'], 'INV-52');
    expect(transport.requests[3].uri.path, '/api/mytmpos/pos/sales');
    expect(
      transport.requests[3].headers['authorization'],
      'Bearer ${session.accessToken}',
    );
    service.close();
  });

  test(
    'rotates a session while preserving the original device identity',
    () async {
      final firstResponse = _sessionResponse(fixedTime);
      final secondResponse = _sessionResponse(
        fixedTime.add(const Duration(minutes: 15)),
        accessToken: 'b' * 64,
        refreshToken: 'c' * 64,
      );
      final transport = _FakeAuthTransport([
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': firstResponse}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': secondResponse}),
        ),
      ]);
      final service = AuthApiService(
        serverUrl: 'https://store.example.com',
        transport: transport,
        clock: () => fixedTime.add(const Duration(minutes: 15)),
      );
      final original = await service.login(
        username: 'cashier',
        password: 'secret',
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS Android',
        platform: 'android',
      );

      final refreshed = await service.refresh(original);

      expect(transport.requests.last.method, 'POST');
      expect(transport.requests.last.uri.path, '/api/mytmpos/auth/refresh');
      final refreshBody = jsonDecode(transport.requests.last.body!) as Map;
      expect(refreshBody['session_id'], original.sessionId);
      expect(refreshBody['device_uuid'], deviceUuid);
      expect(refreshBody['refresh_token'], original.refreshToken);
      expect(refreshed.accessToken, 'b' * 64);
      expect(refreshed.refreshToken, 'c' * 64);
      expect(refreshed.deviceUuid, deviceUuid);
      service.close();
    },
  );

  test(
    'synchronizes shared POS drafts and finalizes them by server ID',
    () async {
      final transaction = {
        'id': 64,
        'kind': 'draft',
        'total': 140,
        'product_units': 2,
      };
      final transport = _FakeAuthTransport([
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': _sessionResponse(fixedTime)}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'data': [transaction],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 100,
              'total': 1,
            },
          }),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': transaction}),
        ),
        ApiHttpResponse(
          statusCode: 201,
          body: jsonEncode({'data': transaction}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({'data': transaction}),
        ),
        ApiHttpResponse(
          statusCode: 201,
          body: jsonEncode({'data': transaction}),
        ),
        ApiHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'data': {'id': 64},
          }),
        ),
      ]);
      final service = AuthApiService(
        serverUrl: 'https://store.example.com',
        transport: transport,
        clock: () => fixedTime,
      );
      final session = await service.login(
        username: 'cashier',
        password: 'secret',
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS Android',
        platform: 'android',
      );
      const requestUuid = 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82';
      const sale = <String, Object?>{
        'location_id': 9,
        'items': [
          {'variation_id': 31, 'quantity': 2},
        ],
      };

      final drafts = await service.fetchPosTransactions(
        session,
        locationId: 9,
        kind: 'draft',
      );
      final detail = await service.fetchPosTransaction(session, 64);
      await service.createPosDraft(session, {
        ...sale,
        'kind': 'draft',
        'request_uuid': requestUuid,
      });
      await service.updatePosDraft(session, 64, {...sale, 'kind': 'draft'});
      await service.finalizePosDraft(session, 64, {
        ...sale,
        'request_uuid': requestUuid,
        'expected_total': 140,
      });
      await service.deletePosDraft(session, 64);

      expect(drafts['items'], [transaction]);
      expect(drafts['meta']['last_page'], 1);
      expect(detail['id'], 64);
      expect(transport.requests[1].uri.queryParameters, {
        'location_id': '9',
        'kind': 'draft',
        'page': '1',
        'per_page': '100',
      });
      expect(
        transport.requests[2].uri.path,
        '/api/mytmpos/pos/transactions/64',
      );
      expect(transport.requests[3].uri.path, '/api/mytmpos/pos/drafts');
      expect(transport.requests[4].method, 'PUT');
      expect(
        transport.requests[5].uri.path,
        '/api/mytmpos/pos/drafts/64/finalize',
      );
      expect(transport.requests[6].method, 'DELETE');
      service.close();
    },
  );

  test('opens and closes the authorized POS cash register', () async {
    final transport = _FakeAuthTransport([
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({'data': _sessionResponse(fixedTime)}),
      ),
      ApiHttpResponse(
        statusCode: 201,
        body: jsonEncode({
          'data': {'id': 42, 'status': 'open', 'location_id': 9},
        }),
      ),
      ApiHttpResponse(
        statusCode: 200,
        body: jsonEncode({
          'data': {'id': 42, 'status': 'closed', 'location_id': 9},
        }),
      ),
    ]);
    final service = AuthApiService(
      serverUrl: 'https://store.example.com',
      transport: transport,
      clock: () => fixedTime,
    );
    final session = await service.login(
      username: 'cashier',
      password: 'secret',
      deviceUuid: deviceUuid,
      deviceName: 'MyTMPOS Android',
      platform: 'android',
    );

    await service.openPosRegister(session, 9, 2500);
    await service.closePosRegister(
      session,
      9,
      closingAmount: 4600,
      totalCardSlips: 3,
      totalCheques: 1,
      closingNote: 'Clôture du jour',
    );

    expect(transport.requests[1].uri.path, '/api/mytmpos/pos/register/open');
    expect(jsonDecode(transport.requests[1].body!)['opening_amount'], 2500);
    expect(transport.requests[2].uri.path, '/api/mytmpos/pos/register/close');
    final closeBody = jsonDecode(transport.requests[2].body!) as Map;
    expect(closeBody['location_id'], 9);
    expect(closeBody['closing_amount'], 4600);
    expect(closeBody['total_card_slips'], 3);
    expect(closeBody['total_cheques'], 1);
    expect(closeBody['closing_note'], 'Clôture du jour');
    service.close();
  });
}

Map<String, Object?> _sessionResponse(
  DateTime serverTime, {
  String? accessToken,
  String? refreshToken,
}) {
  return {
    'session_id': 'f8ba975b-7d59-45f2-8d85-f68af895c152',
    'access_token': accessToken ?? List.filled(64, 'a').join(),
    'refresh_token': refreshToken ?? List.filled(64, 'r').join(),
    'access_expires_at': serverTime
        .add(const Duration(minutes: 15))
        .toIso8601String(),
    'refresh_expires_at': serverTime
        .add(const Duration(days: 30))
        .toIso8601String(),
    'offline_grace_days': 30,
    'server_time': serverTime.toIso8601String(),
    'device': {
      'id': 8,
      'uuid': 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
      'name': 'MyTMPOS Android',
      'platform': 'android',
    },
    'user': {
      'id': 17,
      'username': 'cashier',
      'full_name': 'Camille Marchand',
      'email': 'camille@example.com',
      'phone': '0123456789',
    },
    'business': {
      'id': 4,
      'name': 'Boutique centrale',
      'time_zone': 'Africa/Douala',
      'currency': {'name': 'Franc CFA', 'code': 'XAF', 'symbol': 'FCFA'},
    },
    'subscription': {
      'active': true,
      'expires_at': serverTime.add(const Duration(days: 60)).toIso8601String(),
    },
    'permissions': ['sell.create', 'location.9'],
    'locations': [
      {
        'id': 9,
        'name': 'Boutique centre',
        'code': 'CTR',
        'address': 'Centre-ville',
        'phone': '0123456789',
        'email': 'centre@example.com',
      },
    ],
    'can_manage_business_devices': false,
  };
}

Map<String, Object?> _dashboardResponse(DateTime generatedAt) => {
  'generated_at': generatedAt.toIso8601String(),
  'business_date': '2025-06-01',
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

Map<String, Object?> _catalogResponse(String syncToken) => {
  'items': [],
  'filters': {'categories': [], 'brands': []},
  'promotions': [],
  'recently_sold': [],
  'meta': {
    'page': 2,
    'per_page': 25,
    'total': 0,
    'last_page': 1,
    'has_more': false,
    'sync_token': syncToken,
  },
};

class _FakeAuthRequest {
  const _FakeAuthRequest({
    required this.uri,
    required this.method,
    required this.headers,
    required this.body,
  });

  final Uri uri;
  final String method;
  final Map<String, String> headers;
  final String? body;
}

class _FakeAuthTransport implements AuthHttpTransport {
  _FakeAuthTransport(this._responses);

  final List<ApiHttpResponse> _responses;
  final requests = <_FakeAuthRequest>[];

  @override
  Future<ApiHttpResponse> send(
    Uri uri, {
    required String method,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    requests.add(
      _FakeAuthRequest(uri: uri, method: method, headers: headers, body: body),
    );
    return _responses.removeAt(0);
  }

  @override
  void close() {}
}
