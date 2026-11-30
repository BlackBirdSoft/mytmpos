import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/config/app_settings.dart';
import 'package:mytmpos/core/config/app_settings_repository.dart';
import 'package:mytmpos/core/network/server_diagnostics.dart';

void main() {
  const healthResponse = ApiHttpResponse(
    statusCode: 200,
    body: '{"status":"ok"}',
  );
  const compatibleResponse = ApiHttpResponse(
    statusCode: 200,
    body: '{"contract":"mytmpos","api_version":"1.0.0","min_client_version":"0.1.0","features":["server_health","api_compatibility"],"warnings":[]}',
  );

  test('checks the actual Module 1 paths and compatibility contract', () async {
    final transport = _FakeTransport([healthResponse, compatibleResponse]);
    final service = _service(transport: transport);

    final report = await service.checkServer(
      Uri.parse('http://ticketmarchand.test:8088/shop/'),
      appVersion: '0.1.0',
    );

    expect(report.availability.state, DiagnosticState.operational);
    expect(report.compatibility.state, DiagnosticState.operational);
    expect(transport.requests, [
      Uri.parse('http://ticketmarchand.test:8088/shop/api/mytmpos/health'),
      Uri.parse(
        'http://ticketmarchand.test:8088/shop/api/mytmpos/compatibility',
      ),
    ]);
    service.close();
  });

  test(
    'reports optional server warnings without marking the API incompatible',
    () async {
      final transport = _FakeTransport([
        healthResponse,
        const ApiHttpResponse(
          statusCode: 200,
          body: '{"contract":"mytmpos","api_version":"1.0.2","min_client_version":"0.1.0","features":["server_health","api_compatibility"],"warnings":["Mise à jour recommandée"]}',
        ),
      ]);
      final service = _service(transport: transport);

      final report = await service.checkServer(
        Uri.parse('https://store.example.com'),
        appVersion: '0.1.0',
      );

      expect(report.compatibility.state, DiagnosticState.warning);
      expect(report.compatibility.messageKey, 'apiCompatibleWarnings');
      service.close();
    },
  );

  test('marks missing required capabilities as incompatible', () async {
    final service = _service(
      transport: _FakeTransport([
        healthResponse,
        const ApiHttpResponse(
          statusCode: 200,
          body: '{"contract":"mytmpos","api_version":"1.0.0","min_client_version":"0.1.0","features":["server_health"],"warnings":[]}',
        ),
      ]),
    );

    final report = await service.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );

    expect(report.compatibility.state, DiagnosticState.error);
    expect(report.compatibility.messageKey, 'apiIncompatible');
    service.close();
  });

  test('distinguishes no network, DNS failure, and request timeout', () async {
    final offline = _service(
      transport: _FakeTransport([]),
      networkStatusReader: _FakeNetworkStatus(false),
    );
    final offlineReport = await offline.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );
    expect(offlineReport.network.messageKey, 'noNetwork');
    expect(offlineReport.availability.state, DiagnosticState.notChecked);
    offline.close();

    final dns = _service(
      transport: _FakeTransport(
        [],
        failure: const SocketException('Failed host lookup'),
      ),
    );
    final dnsReport = await dns.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );
    expect(dnsReport.availability.messageKey, 'dnsFailure');
    dns.close();

    final timeout = _service(
      transport: _FakeTransport([], failure: TimeoutException('timed out')),
    );
    final timeoutReport = await timeout.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );
    expect(timeoutReport.availability.messageKey, 'requestTimeout');
    timeout.close();

    final certificateFailure = _service(
      transport: _FakeTransport(
        [],
        failure: const HandshakeException('certificate rejected'),
      ),
    );
    final certificateReport = await certificateFailure.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );
    expect(certificateReport.availability.messageKey, 'certificateFailure');
    certificateFailure.close();
  });

  test('distinguishes an HTTP server error from API incompatibility', () async {
    final service = _service(
      transport: _FakeTransport([
        const ApiHttpResponse(
          statusCode: 503,
          body: '{"message":"unavailable"}',
        ),
      ]),
    );

    final report = await service.checkServer(
      Uri.parse('https://store.example.com'),
      appVersion: '0.1.0',
    );

    expect(report.availability.messageKey, 'serverFailure');
    expect(report.compatibility.state, DiagnosticState.notChecked);
    service.close();
  });
}

ServerDiagnosticsService _service({
  required ApiTransport transport,
  NetworkStatusReader? networkStatusReader,
}) {
  return ServerDiagnosticsService(
    settingsRepository: _FakeSettingsRepository(),
    transport: transport,
    networkStatusReader: networkStatusReader ?? _FakeNetworkStatus(true),
    appVersionLoader: () async => '0.1.0',
    requestTimeout: const Duration(milliseconds: 100),
  );
}

class _FakeTransport implements ApiTransport {
  _FakeTransport(this._responses, {this.failure});

  final List<ApiHttpResponse> _responses;
  final Object? failure;
  final requests = <Uri>[];

  @override
  Future<ApiHttpResponse> get(Uri uri) async {
    requests.add(uri);
    if (failure case final error?) {
      throw error;
    }
    return _responses.removeAt(0);
  }

  @override
  void close() {}
}

class _FakeNetworkStatus implements NetworkStatusReader {
  const _FakeNetworkStatus(this.connected);

  final bool connected;

  @override
  Future<bool> hasNetworkConnection() async => connected;
}

class _FakeSettingsRepository implements AppSettingsRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<AppSettings> load() async => const AppSettings();

  @override
  Future<void> save(AppSettings settings) async {}

  @override
  Future<void> verifyReadable() async {}
}
