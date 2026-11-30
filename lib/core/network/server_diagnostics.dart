import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_settings.dart';
import '../config/app_settings_repository.dart';
import 'server_url_validator.dart';

enum DiagnosticState { operational, warning, error, notChecked }

class DiagnosticCheck {
  const DiagnosticCheck({
    required this.state,
    required this.messageKey,
    this.technicalDetail,
  });

  final DiagnosticState state;
  final String messageKey;
  final String? technicalDetail;
}

class ServerDiagnosticsReport {
  const ServerDiagnosticsReport({
    required this.network,
    required this.availability,
    required this.compatibility,
    required this.storage,
    required this.appVersion,
  });

  final DiagnosticCheck network;
  final DiagnosticCheck availability;
  final DiagnosticCheck compatibility;
  final DiagnosticCheck storage;
  final String appVersion;
}

class ApiHttpResponse {
  const ApiHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

abstract interface class ApiTransport {
  Future<ApiHttpResponse> get(Uri uri);

  void close();
}

class IoApiTransport implements ApiTransport {
  IoApiTransport({this.timeout = const Duration(seconds: 8)});

  final Duration timeout;
  HttpClient? _client;

  @override
  Future<ApiHttpResponse> get(Uri uri) async {
    final client = _client ??= (HttpClient()..connectionTimeout = timeout);
    final request = await client.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    return ApiHttpResponse(statusCode: response.statusCode, body: body);
  }

  @override
  void close() => _client?.close(force: true);
}

abstract interface class NetworkStatusReader {
  Future<bool> hasNetworkConnection();
}

class ConnectivityNetworkStatusReader implements NetworkStatusReader {
  ConnectivityNetworkStatusReader({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> hasNetworkConnection() async {
    final results = await _connectivity.checkConnectivity();
    return results.any((result) => result != ConnectivityResult.none);
  }
}

class ServerDiagnosticsService {
  ServerDiagnosticsService({
    required this.settingsRepository,
    ApiTransport? transport,
    NetworkStatusReader? networkStatusReader,
    Future<String> Function()? appVersionLoader,
    Duration requestTimeout = const Duration(seconds: 8),
  }) : _transport = transport ?? IoApiTransport(timeout: requestTimeout),
       _networkStatusReader =
           networkStatusReader ?? ConnectivityNetworkStatusReader(),
       _appVersionLoader = appVersionLoader ?? _loadInstalledAppVersion,
       _requestTimeout = requestTimeout;

  static const _requiredFeatures = {'server_health', 'api_compatibility'};
  static const _clientApiMajorVersion = 1;

  final AppSettingsRepository settingsRepository;
  final ApiTransport _transport;
  final NetworkStatusReader _networkStatusReader;
  final Future<String> Function() _appVersionLoader;
  final Duration _requestTimeout;

  Future<ServerDiagnosticsReport> run(AppSettings settings) async {
    final version = await _loadVersion();
    final storage = await _checkStorage();
    final uri = settings.serverUrl == null
        ? null
        : ServerUrlValidator.parse(settings.serverUrl!);

    if (uri == null) {
      return ServerDiagnosticsReport(
        network: const DiagnosticCheck(
          state: DiagnosticState.notChecked,
          messageKey: 'notChecked',
        ),
        availability: const DiagnosticCheck(
          state: DiagnosticState.error,
          messageKey: 'serverAddressInvalid',
        ),
        compatibility: const DiagnosticCheck(
          state: DiagnosticState.notChecked,
          messageKey: 'apiNotChecked',
        ),
        storage: storage,
        appVersion: version,
      );
    }

    final checks = await checkServer(uri, appVersion: version);
    return ServerDiagnosticsReport(
      network: checks.network,
      availability: checks.availability,
      compatibility: checks.compatibility,
      storage: storage,
      appVersion: version,
    );
  }

  Future<ServerDiagnosticsReport> checkServer(
    Uri serverUri, {
    String? appVersion,
  }) async {
    final version = appVersion ?? await _loadVersion();
    final network = await _checkNetwork();
    if (network.state == DiagnosticState.error) {
      return ServerDiagnosticsReport(
        network: network,
        availability: const DiagnosticCheck(
          state: DiagnosticState.notChecked,
          messageKey: 'serverNotTested',
        ),
        compatibility: const DiagnosticCheck(
          state: DiagnosticState.notChecked,
          messageKey: 'apiNotChecked',
        ),
        storage: const DiagnosticCheck(
          state: DiagnosticState.notChecked,
          messageKey: 'storageNotChecked',
        ),
        appVersion: version,
      );
    }

    final availability = await _checkHealth(serverUri);
    final compatibility = availability.state == DiagnosticState.operational
        ? await _checkCompatibility(serverUri, version)
        : const DiagnosticCheck(
            state: DiagnosticState.notChecked,
            messageKey: 'apiNotChecked',
          );
    return ServerDiagnosticsReport(
      network: network,
      availability: availability,
      compatibility: compatibility,
      storage: const DiagnosticCheck(
        state: DiagnosticState.notChecked,
        messageKey: 'storageNotChecked',
      ),
      appVersion: version,
    );
  }

  Future<DiagnosticCheck> _checkNetwork() async {
    try {
      final connected = await _networkStatusReader
          .hasNetworkConnection()
          .timeout(_requestTimeout);
      return connected
          ? const DiagnosticCheck(
              state: DiagnosticState.operational,
              messageKey: 'networkDetected',
            )
          : const DiagnosticCheck(
              state: DiagnosticState.error,
              messageKey: 'noNetwork',
              technicalDetail: 'ConnectivityResult.none',
            );
    } on TimeoutException {
      return const DiagnosticCheck(
        state: DiagnosticState.warning,
        messageKey: 'networkStatusUnavailable',
        technicalDetail: 'Network status check timed out.',
      );
    } on Exception catch (error) {
      return DiagnosticCheck(
        state: DiagnosticState.warning,
        messageKey: 'networkCheckFailed',
        technicalDetail: error.runtimeType.toString(),
      );
    }
  }

  Future<DiagnosticCheck> _checkHealth(Uri baseUri) async {
    try {
      final response = await _request(_endpoint(baseUri, 'health'));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _httpFailure(response.statusCode);
      }

      final payload = _decodeObject(response.body);
      if (payload['status'] != 'ok') {
        return const DiagnosticCheck(
          state: DiagnosticState.error,
          messageKey: 'healthResponseUnexpected',
          technicalDetail: 'Unexpected health response schema.',
        );
      }
      return const DiagnosticCheck(
        state: DiagnosticState.operational,
        messageKey: 'serverAccessible',
      );
    } on TimeoutException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'requestTimeout',
        technicalDetail: 'Request timeout.',
      );
    } on HandshakeException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'certificateFailure',
        technicalDetail:
            'TLS handshake failed; certificate validation remains enabled.',
      );
    } on SocketException catch (error) {
      return _socketFailure(error);
    } on FormatException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'serverResponseInvalid',
        technicalDetail: 'Health response was not valid JSON.',
      );
    } on Exception catch (error) {
      return DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'serverNotAccessible',
        technicalDetail: error.runtimeType.toString(),
      );
    }
  }

  Future<DiagnosticCheck> _checkCompatibility(
    Uri baseUri,
    String appVersion,
  ) async {
    try {
      final response = await _request(_endpoint(baseUri, 'compatibility'));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _httpFailure(response.statusCode);
      }

      final payload = _decodeObject(response.body);
      final apiVersion = _parseVersion(payload['api_version']);
      final minimumClientVersion = _parseVersion(payload['min_client_version']);
      final currentVersion = _parseVersion(appVersion);
      final features = payload['features'];
      final warnings = payload['warnings'];
      final validWarnings =
          warnings is List && warnings.every((warning) => warning is String);

      if (currentVersion == null) {
        return const DiagnosticCheck(
          state: DiagnosticState.error,
          messageKey: 'apiCheckImpossible',
          technicalDetail: 'Installed application version is unavailable.',
        );
      }

      if (payload['contract'] != 'mytmpos' ||
          apiVersion == null ||
          apiVersion.first != _clientApiMajorVersion ||
          minimumClientVersion == null ||
          _compareVersions(currentVersion, minimumClientVersion) < 0 ||
          features is! List ||
          !features.every((feature) => feature is String) ||
          !_requiredFeatures.every(features.contains) ||
          !validWarnings) {
        return const DiagnosticCheck(
          state: DiagnosticState.error,
          messageKey: 'apiIncompatible',
          technicalDetail: 'API contract or required capabilities mismatch.',
        );
      }

      if (warnings.isNotEmpty) {
        return DiagnosticCheck(
          state: DiagnosticState.warning,
          messageKey: 'apiCompatibleWarnings',
          technicalDetail: '${warnings.length} avertissement(s) API.',
        );
      }
      return const DiagnosticCheck(
        state: DiagnosticState.operational,
        messageKey: 'apiCompatible',
      );
    } on TimeoutException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'requestTimeout',
        technicalDetail: 'Request timeout.',
      );
    } on HandshakeException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'certificateFailure',
        technicalDetail:
            'TLS handshake failed; certificate validation remains enabled.',
      );
    } on SocketException catch (error) {
      return _socketFailure(error);
    } on FormatException {
      return const DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'serverResponseInvalid',
        technicalDetail: 'Compatibility response was not valid JSON.',
      );
    } on Exception catch (error) {
      return DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'apiCheckImpossible',
        technicalDetail: error.runtimeType.toString(),
      );
    }
  }

  Future<ApiHttpResponse> _request(Uri uri) =>
      _transport.get(uri).timeout(_requestTimeout);

  Future<DiagnosticCheck> _checkStorage() async {
    try {
      await settingsRepository.verifyReadable();
      return const DiagnosticCheck(
        state: DiagnosticState.operational,
        messageKey: 'storageAvailable',
      );
    } on AppSettingsStorageException catch (error) {
      return DiagnosticCheck(
        state: DiagnosticState.error,
        messageKey: 'storageUnavailable',
        technicalDetail: error.toString(),
      );
    }
  }

  Future<String> _loadVersion() async {
    try {
      return await _appVersionLoader();
    } on Exception {
      return 'inconnue';
    }
  }

  static Future<String> _loadInstalledAppVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  static Map<String, dynamic> _decodeObject(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object.');
    }
    return decoded;
  }

  static Uri _endpoint(Uri baseUri, String endpoint) {
    final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
    return baseUri.replace(
      path: '$basePath/api/mytmpos/$endpoint',
      query: null,
      fragment: null,
    );
  }

  static List<int>? _parseVersion(Object? version) {
    if (version is! String) {
      return null;
    }
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
    if (match == null) {
      return null;
    }
    return [
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ];
  }

  static int _compareVersions(List<int> left, List<int> right) {
    for (var index = 0; index < 3; index++) {
      final comparison = left[index].compareTo(right[index]);
      if (comparison != 0) {
        return comparison;
      }
    }
    return 0;
  }

  static DiagnosticCheck _httpFailure(int statusCode) {
    final serverFailure = statusCode >= 500;
    return DiagnosticCheck(
      state: DiagnosticState.error,
      messageKey: serverFailure ? 'serverFailure' : 'httpFailure',
      technicalDetail: 'HTTP $statusCode',
    );
  }

  static DiagnosticCheck _socketFailure(SocketException error) {
    final message = error.message.toLowerCase();
    final code = error.osError?.errorCode;
    final isDnsFailure =
        message.contains('failed host lookup') ||
        message.contains('no address associated') ||
        code == 11001 ||
        code == -2 ||
        code == 7;

    return DiagnosticCheck(
      state: DiagnosticState.error,
      messageKey: isDnsFailure ? 'dnsFailure' : 'serverNotAccessible',
      technicalDetail: isDnsFailure
          ? 'DNS lookup failed (socket code: ${code ?? 'unknown'}).'
          : 'Socket error (code: ${code ?? 'unknown'}).',
    );
  }

  void close() => _transport.close();
}
