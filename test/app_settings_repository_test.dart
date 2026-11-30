import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/config/app_settings.dart';
import 'package:mytmpos/core/config/app_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SharedPreferencesAppSettingsRepository', () {
    test(
      'persists settings and only removes its own key when cleared',
      () async {
        SharedPreferences.setMockInitialValues({'unrelated.setting': 'keep'});
        final repository = SharedPreferencesAppSettingsRepository();
        const settings = AppSettings(
          serverUrl: 'http://ticketmarchand.test:8088',
          currencyCode: 'EUR',
          datePattern: 'yyyy-MM-dd',
          decimalSeparator: '.',
          thousandsSeparator: ',',
        );

        await repository.save(settings);
        final restored = await SharedPreferencesAppSettingsRepository().load();
        expect(restored.serverUrl, settings.serverUrl);
        expect(restored.currencyCode, settings.currencyCode);
        expect(restored.datePattern, settings.datePattern);
        expect(restored.decimalSeparator, settings.decimalSeparator);
        expect(restored.thousandsSeparator, settings.thousandsSeparator);

        await repository.clear();
        expect(await repository.load(), const AppSettings());
        expect(
          (await SharedPreferences.getInstance()).getString(
            'unrelated.setting',
          ),
          'keep',
        );
      },
    );

    test('reports corrupted stored settings without replacing them', () async {
      SharedPreferences.setMockInitialValues({
        'mytmpos.app_settings.v1': '{invalid',
      });
      final repository = SharedPreferencesAppSettingsRepository();

      await expectLater(
        repository.load(),
        throwsA(isA<AppSettingsStorageException>()),
      );
      expect(
        (await SharedPreferences.getInstance()).getString(
          'mytmpos.app_settings.v1',
        ),
        '{invalid',
      );
    });
  });
}
