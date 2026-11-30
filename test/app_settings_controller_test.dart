import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/app/app_settings_controller.dart';
import 'package:mytmpos/core/config/app_settings.dart';
import 'package:mytmpos/core/config/app_settings_repository.dart';

void main() {
  test(
    'does not clear local settings if offline operations are pending',
    () async {
      final repository = _MemorySettingsRepository(
        const AppSettings(serverUrl: 'https://store.example.com'),
      );
      final resetCoordinator = _PendingOperationsCoordinator(pending: true);
      final controller = AppSettingsController(
        repository: repository,
        resetCoordinator: resetCoordinator,
      );
      await controller.initialize();

      await expectLater(
        controller.resetApplication(),
        throwsA(isA<PendingOperationsException>()),
      );

      expect(repository.clearCalled, isFalse);
      expect(resetCoordinator.clearLocalBusinessDataCalled, isFalse);
      expect(controller.settings?.serverUrl, 'https://store.example.com');
      controller.dispose();
    },
  );

  test(
    'resets the saved configuration when no local operations are pending',
    () async {
      final repository = _MemorySettingsRepository(
        const AppSettings(serverUrl: 'https://store.example.com'),
      );
      final resetCoordinator = _PendingOperationsCoordinator(pending: false);
      final controller = AppSettingsController(
        repository: repository,
        resetCoordinator: resetCoordinator,
      );
      await controller.initialize();

      await controller.resetApplication();

      expect(repository.clearCalled, isTrue);
      expect(resetCoordinator.clearLocalBusinessDataCalled, isTrue);
      expect(controller.settings?.serverUrl, isNull);
      controller.dispose();
    },
  );

  test('changing the server keeps regional display preferences', () async {
    final repository = _MemorySettingsRepository(
      const AppSettings(currencyCode: 'EUR', datePattern: 'yyyy-MM-dd'),
    );
    final controller = AppSettingsController(repository: repository);
    await controller.initialize();

    await controller.saveServerUrl('http://192.168.1.10:8088');

    expect(controller.settings?.serverUrl, 'http://192.168.1.10:8088');
    expect(controller.settings?.currencyCode, 'EUR');
    expect(controller.settings?.datePattern, 'yyyy-MM-dd');
    controller.dispose();
  });
}

class _MemorySettingsRepository implements AppSettingsRepository {
  _MemorySettingsRepository(this.settings);

  AppSettings settings;
  bool clearCalled = false;

  @override
  Future<void> clear() async {
    clearCalled = true;
    settings = const AppSettings();
  }

  @override
  Future<AppSettings> load() async => settings;

  @override
  Future<void> save(AppSettings settings) async {
    this.settings = settings;
  }

  @override
  Future<void> verifyReadable() async {}
}

class _PendingOperationsCoordinator
    implements LocalBusinessDataResetCoordinator {
  _PendingOperationsCoordinator({required this.pending});

  final bool pending;
  bool clearLocalBusinessDataCalled = false;

  @override
  Future<bool> hasUnsynchronizedOperations() async => pending;

  @override
  Future<void> clearLocalBusinessData() async {
    clearLocalBusinessDataCalled = true;
  }
}
