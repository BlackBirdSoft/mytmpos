import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../network/server_diagnostics.dart';
import '../network/server_url_validator.dart';
import 'auth_models.dart';

abstract interface class AuthHttpTransport {
  Future<ApiHttpResponse> send(
    Uri uri, {
    required String method,
    Map<String, String> headers = const {},
    String? body,
  });

  void close();
}

class IoAuthHttpTransport implements AuthHttpTransport {
  IoAuthHttpTransport({this.timeout = const Duration(seconds: 15)});

  final Duration timeout;
  HttpClient? _client;

  @override
  Future<ApiHttpResponse> send(
    Uri uri, {
    required String method,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final client = _client ??= (HttpClient()..connectionTimeout = timeout);
    final request = await client.openUrl(method, uri).timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    }
    headers.forEach(request.headers.set);
    if (body != null) {
      request.write(body);
    }
    final response = await request.close().timeout(timeout);
    final responseBody = await response
        .transform(utf8.decoder)
        .join()
        .timeout(timeout);
    return ApiHttpResponse(statusCode: response.statusCode, body: responseBody);
  }

  @override
  void close() => _client?.close(force: true);
}

class AuthApiService {
  AuthApiService({
    required String serverUrl,
    AuthHttpTransport? transport,
    DateTime Function()? clock,
    Duration timeout = const Duration(seconds: 15),
  }) : _serverUri = ServerUrlValidator.parse(serverUrl),
       _transport = transport ?? IoAuthHttpTransport(timeout: timeout),
       _clock = clock ?? DateTime.now,
       _timeout = timeout {
    if (_serverUri == null) {
      throw const FormatException('Invalid TicketMarchand server URL.');
    }
  }

  final Uri? _serverUri;
  final AuthHttpTransport _transport;
  final DateTime Function() _clock;
  final Duration _timeout;

  Future<AuthSession> login({
    required String username,
    required String password,
    required String deviceUuid,
    required String deviceName,
    required String platform,
  }) async {
    final data = await _request(
      'POST',
      'auth/login',
      body: {
        'username': username,
        'password': password,
        'device_uuid': deviceUuid,
        'device_name': deviceName,
        'platform': platform,
      },
    );
    return _sessionFrom(data, deviceUuid: deviceUuid);
  }

  Future<AuthSession> refresh(AuthSession session) async {
    final data = await _request(
      'POST',
      'auth/refresh',
      body: {
        'session_id': session.sessionId,
        'device_uuid': session.deviceUuid,
        'refresh_token': session.refreshToken,
      },
    );
    return _sessionFrom(data, previous: session);
  }

  Future<AuthSession> fetchSession(AuthSession session) async {
    final data = await _request(
      'GET',
      'auth/session',
      accessToken: session.accessToken,
    );
    return _sessionFrom(data, previous: session);
  }

  Future<AuthLocation> selectWorkLocation(
    AuthSession session,
    int locationId,
  ) async {
    final data = await _request(
      'POST',
      'auth/locations/select',
      accessToken: session.accessToken,
      body: {'location_id': locationId},
    );
    final location = data['location'];
    if (location is! Map) {
      throw const AuthProtocolException(
        'La réponse de sélection de l’emplacement est invalide.',
      );
    }
    return AuthLocation.fromJson(Map<String, dynamic>.from(location));
  }

  Future<Map<String, dynamic>> fetchDashboard(
    AuthSession session,
    int locationId,
  ) {
    return _request(
      'GET',
      'dashboard',
      accessToken: session.accessToken,
      query: {'location_id': '$locationId'},
    );
  }

  Future<Map<String, dynamic>> fetchCatalog(
    AuthSession session, {
    required int locationId,
    String? search,
    String searchBy = 'any',
    int? categoryId,
    int? brandId,
    int page = 1,
    int perPage = 30,
    String? updatedSince,
  }) {
    final query = <String, String>{
      'location_id': '$locationId',
      'search_by': searchBy,
      'page': '$page',
      'per_page': '$perPage',
      'search': ?search,
      'category_id': ?categoryId?.toString(),
      'brand_id': ?brandId?.toString(),
      'updated_since': ?updatedSince,
    };
    return _request(
      'GET',
      'catalog',
      accessToken: session.accessToken,
      query: query,
    );
  }

  Future<Map<String, dynamic>> fetchPosOptions(
    AuthSession session,
    int locationId,
  ) {
    return _request(
      'GET',
      'pos/options',
      accessToken: session.accessToken,
      query: {'location_id': '$locationId'},
    );
  }

  Future<Map<String, dynamic>> openPosRegister(
    AuthSession session,
    int locationId,
    double openingAmount,
  ) {
    return _request(
      'POST',
      'pos/register/open',
      accessToken: session.accessToken,
      body: {'location_id': locationId, 'opening_amount': openingAmount},
    );
  }

  Future<Map<String, dynamic>> closePosRegister(
    AuthSession session,
    int locationId, {
    required double closingAmount,
    required int totalCardSlips,
    required int totalCheques,
    String? closingNote,
  }) {
    return _request(
      'POST',
      'pos/register/close',
      accessToken: session.accessToken,
      body: {
        'location_id': locationId,
        'closing_amount': closingAmount,
        'total_card_slips': totalCardSlips,
        'total_cheques': totalCheques,
        if (closingNote != null && closingNote.trim().isNotEmpty)
          'closing_note': closingNote.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> quotePosSale(
    AuthSession session,
    Map<String, Object?> sale,
  ) {
    return _request(
      'POST',
      'pos/quote',
      accessToken: session.accessToken,
      body: sale,
    );
  }

  Future<Map<String, dynamic>> createPosSale(
    AuthSession session,
    Map<String, Object?> sale,
  ) {
    return _request(
      'POST',
      'pos/sales',
      accessToken: session.accessToken,
      body: sale,
    );
  }

  Future<Map<String, dynamic>> fetchPosTransactions(
    AuthSession session, {
    required int locationId,
    required String kind,
    int page = 1,
    int perPage = 100,
  }) {
    return _request(
      'GET',
      'pos/transactions',
      accessToken: session.accessToken,
      query: {
        'location_id': '$locationId',
        'kind': kind,
        'page': '$page',
        'per_page': '$perPage',
      },
    );
  }

  Future<Map<String, dynamic>> fetchPosTransaction(
    AuthSession session,
    int transactionId,
  ) {
    return _request(
      'GET',
      'pos/transactions/$transactionId',
      accessToken: session.accessToken,
    );
  }

  Future<Map<String, dynamic>> createPosDraft(
    AuthSession session,
    Map<String, Object?> draft,
  ) {
    return _request(
      'POST',
      'pos/drafts',
      accessToken: session.accessToken,
      body: draft,
    );
  }

  Future<Map<String, dynamic>> updatePosDraft(
    AuthSession session,
    int transactionId,
    Map<String, Object?> draft,
  ) {
    return _request(
      'PUT',
      'pos/drafts/$transactionId',
      accessToken: session.accessToken,
      body: draft,
    );
  }

  Future<Map<String, dynamic>> finalizePosDraft(
    AuthSession session,
    int transactionId,
    Map<String, Object?> sale,
  ) {
    return _request(
      'POST',
      'pos/drafts/$transactionId/finalize',
      accessToken: session.accessToken,
      body: sale,
    );
  }

  Future<Map<String, dynamic>> deletePosDraft(
    AuthSession session,
    int transactionId,
  ) {
    return _request(
      'DELETE',
      'pos/drafts/$transactionId',
      accessToken: session.accessToken,
    );
  }

  Future<void> logout(AuthSession session) async {
    await _request(
      'POST',
      'auth/logout',
      accessToken: session.accessToken,
      requireData: false,
    );
  }

  Future<List<AuthorizedDevice>> loadDevices(AuthSession session) async {
    final data = await _request(
      'GET',
      'auth/devices',
      accessToken: session.accessToken,
    );
    final devices = data['devices'];
    if (devices is! List || !devices.every((device) => device is Map)) {
      throw const AuthProtocolException('La liste des appareils est invalide.');
    }
    return List<AuthorizedDevice>.unmodifiable(
      devices.map(
        (device) =>
            AuthorizedDevice.fromJson(Map<String, dynamic>.from(device as Map)),
      ),
    );
  }

  Future<void> revokeDevice(AuthSession session, int deviceId) async {
    await _request(
      'DELETE',
      'auth/devices/$deviceId',
      accessToken: session.accessToken,
      requireData: false,
    );
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String endpoint, {
    Map<String, Object?>? body,
    String? accessToken,
    Map<String, String>? query,
    bool requireData = true,
  }) async {
    final baseUri = _serverUri!;
    if (!AuthTransportPolicy.allows(baseUri)) {
      throw const AuthTransportException(
        'HTTPS est obligatoire pour authentifier un serveur distant.',
      );
    }

    final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
    final uri = baseUri.replace(
      path: '$basePath/api/mytmpos/$endpoint',
      queryParameters: query,
      fragment: null,
    );
    final headers = <String, String>{};
    if (accessToken != null) {
      headers[HttpHeaders.authorizationHeader] = 'Bearer $accessToken';
    }

    late ApiHttpResponse response;
    try {
      response = await _transport
          .send(
            uri,
            method: method,
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthNetworkException('Le serveur ne répond pas à temps.');
    } on SocketException {
      throw const AuthNetworkException(
        'Le serveur TicketMarchand est inaccessible.',
      );
    } on HttpException {
      throw const AuthNetworkException(
        'La connexion au serveur TicketMarchand a échoué.',
      );
    } on HandshakeException {
      throw const AuthNetworkException(
        'Le certificat HTTPS du serveur est invalide.',
      );
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = _decodeObject(response.body);
    } on AuthProtocolException {
      if (response.statusCode >= 500) {
        throw AuthApiException(
          'Le serveur TicketMarchand rencontre un problème.',
          statusCode: response.statusCode,
        );
      }
      rethrow;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['message'];
      final code = decoded['code'];
      throw AuthApiException(
        message is String ? message : 'La requête d’authentification a échoué.',
        statusCode: response.statusCode,
        code: code is String ? code : null,
      );
    }

    final data = decoded['data'];
    if (!requireData) {
      return data is Map
          ? Map<String, dynamic>.from(data)
          : <String, dynamic>{};
    }
    if (data is List) {
      final result = <String, dynamic>{'items': data};
      if (decoded['meta'] is Map) {
        result['meta'] = Map<String, dynamic>.from(decoded['meta'] as Map);
      }
      return result;
    }
    if (data is! Map) {
      throw const AuthProtocolException(
        'La réponse d’authentification ne contient pas les données attendues.',
      );
    }
    return Map<String, dynamic>.from(data);
  }

  AuthSession _sessionFrom(
    Map<String, dynamic> data, {
    AuthSession? previous,
    String? deviceUuid,
  }) {
    try {
      return AuthSession.fromServerJson(
        data,
        serverUrl: _serverUri.toString(),
        receivedAt: _clock(),
        previous: previous,
        deviceUuid: deviceUuid,
      );
    } on FormatException catch (error) {
      throw AuthProtocolException(
        'Les informations de session reçues sont invalides.',
        cause: error,
      );
    }
  }

  static Map<String, dynamic> _decodeObject(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (error) {
      throw AuthProtocolException(
        'Le serveur a retourné une réponse JSON invalide.',
        cause: error,
      );
    }
    if (decoded is! Map) {
      throw const AuthProtocolException('La réponse du serveur est invalide.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  void close() => _transport.close();
}

abstract final class AuthTransportPolicy {
  static bool allows(Uri uri) {
    if (uri.scheme == 'https') {
      return true;
    }
    if (uri.scheme != 'http') {
      return false;
    }

    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.test')) {
      return true;
    }

    final address = InternetAddress.tryParse(host);
    if (address == null) {
      return false;
    }
    final bytes = address.rawAddress;
    if (bytes.length == 4) {
      return bytes[0] == 10 ||
          bytes[0] == 127 ||
          (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
          (bytes[0] == 192 && bytes[1] == 168) ||
          (bytes[0] == 169 && bytes[1] == 254);
    }
    if (bytes.length == 16) {
      return address.isLoopback ||
          (bytes[0] & 0xfe) == 0xfc ||
          (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
    }
    return false;
  }
}

class AuthApiException implements Exception {
  const AuthApiException(this.message, {required this.statusCode, this.code});

  final String message;
  final int statusCode;
  final String? code;

  @override
  String toString() => message;
}

class AuthNetworkException implements Exception {
  const AuthNetworkException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthTransportException implements Exception {
  const AuthTransportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthProtocolException implements Exception {
  const AuthProtocolException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? message : '$message (${cause.runtimeType})';
}
