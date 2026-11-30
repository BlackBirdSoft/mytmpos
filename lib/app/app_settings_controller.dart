import 'package:flutter/foundation.dart';

import '../core/config/app_settings.dart';
import '../core/config/app_settings_repository.dart';
import '../core/network/server_url_validator.dart';

abstract interface class LocalBusinessDataResetCoordinator {
  Future<bool> hasUnsynchronizedOperations();

  Future<void> clearLocalBusinessData();
}

class NoBusinessDataYetResetCoordinator
    implements LocalBusinessDataResetCoordinator {
  @override
  Future<bool> hasUnsynchronizedOperations() async => false;

  @override
  Future<void> clearLocalBusinessData() async {}
}

class CompositeBusinessDataResetCoordinator
    implements LocalBusinessDataResetCoordinator {
  const CompositeBusinessDataResetCoordinator(this.coordinators);

  final List<LocalBusinessDataResetCoordinator> coordinators;

  @override
  Future<bool> hasUnsynchronizedOperations() async {
    for (final coordinator in coordinators) {
      if (await coordinator.hasUnsynchronizedOperations()) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> clearLocalBusinessData() async {
    for (final coordinator in coordinators) {
      await coordinator.clearLocalBusinessData();
    }
  }
}

class PendingOperationsException implements Exception {
  const PendingOperationsException();
}

class AppSettingsController extends ChangeNotifier {
  AppSettingsController({
    required this.repository,
    LocalBusinessDataResetCoordinator? resetCoordinator,
  }) : _resetCoordinator =
           resetCoordinator ?? NoBusinessDataYetResetCoordinator();

  final AppSettingsRepository repository;
  final LocalBusinessDataResetCoordinator _resetCoordinator;

  AppSettings? settings;
  Object? initializationError;
  bool isLoading = true;

  Future<void> initialize() async {
    isLoading = true;
    initializationError = null;
    notifyListeners();
    try {
      settings = await repository.load();
    } on Exception catch (error) {
      initializationError = error;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveServerUrl(String input) async {
    final uri = ServerUrlValidator.parse(input);
    if (uri == null) {
      throw const FormatException('Invalid server URL.');
    }
    final current = settings ?? const AppSettings();
    await _save(current.copyWith(serverUrl: uri.toString()));
  }

  Future<void> saveRegionalSettings({
    required String languageCode,
    required String currencyCode,
    required String datePattern,
    required String decimalSeparator,
    required String thousandsSeparator,
  }) async {
    if (languageCode != 'fr' ||
        !AppSettings.supportedCurrencies.contains(currencyCode) ||
        !AppSettings.supportedDatePatterns.contains(datePattern) ||
        !AppSettings.supportedSeparators.contains(decimalSeparator) ||
        !AppSettings.supportedSeparators.contains(thousandsSeparator) ||
        decimalSeparator == thousandsSeparator) {
      throw const FormatException('Invalid regional settings.');
    }

    final current = settings ?? const AppSettings();
    await _save(
      current.copyWith(
        languageCode: languageCode,
        currencyCode: currencyCode,
        datePattern: datePattern,
        decimalSeparator: decimalSeparator,
        thousandsSeparator: thousandsSeparator,
      ),
    );
  }

  Future<void> resetConfiguration() async {
    await _save(const AppSettings());
  }

  Future<void> resetApplication() async {
    if (await _resetCoordinator.hasUnsynchronizedOperations()) {
      throw const PendingOperationsException();
    }
    await _resetCoordinator.clearLocalBusinessData();
    await repository.clear();
    settings = const AppSettings();
    notifyListeners();
  }

  Future<void> _save(AppSettings next) async {
    await repository.save(next);
    settings = next;
    initializationError = null;
    isLoading = false;
    notifyListeners();
  }
}
