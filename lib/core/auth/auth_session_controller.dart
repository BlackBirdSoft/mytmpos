import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

import 'auth_api_service.dart';
import 'auth_models.dart';
import 'auth_secure_storage.dart';

class AuthSessionController extends ChangeNotifier {
  AuthSessionController({
    required this.api,
    required this.repository,
    required this.pinService,
    LocalAuthentication? localAuthentication,
    DateTime Function()? clock,
  }) : _localAuthentication = localAuthentication ?? LocalAuthentication(),
       _clock = clock ?? DateTime.now;

  static const _lockAfterInactivity = Duration(minutes: 5);

  final AuthApiService api;
  final AuthSessionRepository repository;
  final AuthPinService pinService;
  final LocalAuthentication _localAuthentication;
  final DateTime Function() _clock;

  AuthSession? session;
  Object? startupError;
  bool isLoading = true;
  bool isBusy = false;
  bool isLocked = true;
  bool isOffline = false;
  bool requiresPinSetup = false;
  AuthLocation? selectedWorkLocation;
  String? notice;
  Timer? _lockTimer;

  bool get requiresLogin => session == null;

  Future<void> initialize() async {
    isLoading = true;
    startupError = null;
    notifyListeners();
    try {
      final saved = await repository.loadSession();
      if (saved != null) {
        await _restore(saved);
        if (session != null) {
          await _restoreWorkLocation(session!);
        }
      }
    } on AuthSessionStorageException catch (error) {
      startupError = error;
    } on AuthApiException catch (error) {
      startupError = error;
    } on AuthProtocolException catch (error) {
      startupError = error;
    } on AuthTransportException catch (error) {
      startupError = error;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn({
    required String username,
    required String password,
  }) async {
    isBusy = true;
    notice = null;
    notifyListeners();
    try {
      final deviceUuid = await repository.getOrCreateDeviceUuid();
      final current = await api.login(
        username: username.trim(),
        password: password,
        deviceUuid: deviceUuid,
        deviceName: 'MyTMPOS ${Platform.operatingSystem}',
        platform: Platform.isAndroid ? 'android' : 'ios',
      );
      await repository.saveSession(current);
      session = current;
      isOffline = false;
      isLocked = true;
      requiresPinSetup = !await pinService.hasPinForUser(current.userId);
      await _restoreWorkLocation(current);
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> setPin({
    required String pin,
    required String confirmation,
    required bool enableBiometrics,
  }) async {
    final current = session;
    if (current == null) {
      throw StateError('A server session is required before setting a PIN.');
    }
    if (pin != confirmation) {
      throw const FormatException('Les codes PIN ne correspondent pas.');
    }
    if (enableBiometrics && !await hasBiometrics()) {
      throw const AuthBiometricUnavailableException();
    }
    await pinService.setPin(
      userId: current.userId,
      pin: pin,
      biometricEnabled: enableBiometrics,
    );
    requiresPinSetup = false;
    _unlock();
  }

  Future<PinVerification> unlockWithPin(String pin) async {
    final current = session;
    if (current == null) {
      return PinVerification.setupRequired;
    }
    final result = await pinService.verifyPin(userId: current.userId, pin: pin);
    if (result == PinVerification.accepted) {
      _unlock();
    }
    return result;
  }

  Future<bool> unlockWithBiometrics() async {
    final current = session;
    if (current == null ||
        !await pinService.biometricEnabledForUser(current.userId)) {
      return false;
    }
    final authenticated = await _localAuthentication.authenticate(
      localizedReason: 'Déverrouiller MyTMPOS',
      biometricOnly: true,
      persistAcrossBackgrounding: true,
    );
    if (authenticated) {
      _unlock();
    }
    return authenticated;
  }

  Future<bool> hasBiometrics() async =>
      (await _localAuthentication.getAvailableBiometrics()).isNotEmpty;

  Future<bool> canUnlockBiometrically() async {
    final current = session;
    return current != null &&
        await pinService.biometricEnabledForUser(current.userId) &&
        await hasBiometrics();
  }

  void recordActivity() {
    if (session != null && !isLocked) {
      _scheduleLock();
    }
  }

  void lock() {
    _lockTimer?.cancel();
    if (session != null && !isLocked) {
      isLocked = true;
      notifyListeners();
    }
  }

  Future<List<AuthorizedDevice>> loadDevices() async {
    final current = await _ensureFreshSession();
    try {
      return await api.loadDevices(current);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      final refreshed = await _refresh(current);
      return api.loadDevices(refreshed);
    }
  }

  Future<void> revokeDevice(int deviceId) async {
    final current = await _ensureFreshSession();
    try {
      await api.revokeDevice(current, deviceId);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      final refreshed = await _refresh(current);
      await api.revokeDevice(refreshed, deviceId);
    }

    if (session?.deviceId == deviceId) {
      await _clearLocalSession(clearPin: true);
    }
  }

  Future<void> selectWorkLocation(int locationId) async {
    if (isOffline) {
      throw const AuthNetworkException(
        'Une connexion au serveur est nécessaire pour changer d’emplacement.',
      );
    }

    var current = await _ensureFreshSession();
    if (!current.locations.any((location) => location.id == locationId)) {
      throw const AuthApiException(
        'Cet emplacement ne fait pas partie de vos autorisations.',
        statusCode: 403,
        code: 'location_forbidden',
      );
    }

    AuthLocation selected;
    try {
      selected = await api.selectWorkLocation(current, locationId);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      current = await _refresh(current);
      if (!current.locations.any((location) => location.id == locationId)) {
        throw const AuthApiException(
          'Vos droits ne permettent plus d’utiliser cet emplacement.',
          statusCode: 403,
          code: 'location_forbidden',
        );
      }
      selected = await api.selectWorkLocation(current, locationId);
    }

    if (selected.id != locationId) {
      throw const AuthProtocolException(
        'Le serveur a retourné un emplacement différent de celui demandé.',
      );
    }
    await repository.saveWorkLocation(current, selected.id);
    selectedWorkLocation = selected;
    notifyListeners();
  }

  Future<Map<String, dynamic>> fetchDashboard() async {
    var current = await _ensureFreshSession();
    var location = selectedWorkLocation;
    if (location == null) {
      throw StateError('A work location must be selected first.');
    }

    try {
      return await api.fetchDashboard(current, location.id);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      current = await _refresh(current);
      location = selectedWorkLocation;
      if (location == null) {
        throw StateError('No authorized work location is available.');
      }
      return api.fetchDashboard(current, location.id);
    }
  }

  Future<Map<String, dynamic>> fetchCatalog({
    String? search,
    String searchBy = 'any',
    int? categoryId,
    int? brandId,
    int page = 1,
    int perPage = 30,
    String? updatedSince,
  }) async {
    var current = await _ensureFreshSession();
    var location = selectedWorkLocation;
    if (location == null) {
      throw StateError('A work location must be selected first.');
    }

    try {
      return await api.fetchCatalog(
        current,
        locationId: location.id,
        search: search,
        searchBy: searchBy,
        categoryId: categoryId,
        brandId: brandId,
        page: page,
        perPage: perPage,
        updatedSince: updatedSince,
      );
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      current = await _refresh(current);
      location = selectedWorkLocation;
      if (location == null) {
        throw StateError('No authorized work location is available.');
      }
      return api.fetchCatalog(
        current,
        locationId: location.id,
        search: search,
        searchBy: searchBy,
        categoryId: categoryId,
        brandId: brandId,
        page: page,
        perPage: perPage,
        updatedSince: updatedSince,
      );
    }
  }

  Future<Map<String, dynamic>> fetchPosOptions() {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      return api.fetchPosOptions(current, location.id);
    });
  }

  Future<Map<String, dynamic>> openPosRegister(double openingAmount) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      return api.openPosRegister(current, location.id, openingAmount);
    });
  }

  Future<Map<String, dynamic>> closePosRegister({
    required double closingAmount,
    required int totalCardSlips,
    required int totalCheques,
    String? closingNote,
  }) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      return api.closePosRegister(
        current,
        location.id,
        closingAmount: closingAmount,
        totalCardSlips: totalCardSlips,
        totalCheques: totalCheques,
        closingNote: closingNote,
      );
    });
  }

  Future<Map<String, dynamic>> quotePosSale(Map<String, Object?> sale) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      final request = Map<String, Object?>.from(sale)
        ..['location_id'] = location.id;
      return api.quotePosSale(current, request);
    });
  }

  Future<Map<String, dynamic>> createPosSale(Map<String, Object?> sale) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      final request = Map<String, Object?>.from(sale)
        ..['location_id'] = location.id;
      return api.createPosSale(current, request);
    });
  }

  Future<Map<String, dynamic>> fetchPosTransactions(
    String kind, {
    int page = 1,
    int perPage = 100,
  }) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      return api.fetchPosTransactions(
        current,
        locationId: location.id,
        kind: kind,
        page: page,
        perPage: perPage,
      );
    });
  }

  Future<Map<String, dynamic>> fetchPosTransaction(int transactionId) {
    return _authorizedPosRequest(
      (current) => api.fetchPosTransaction(current, transactionId),
    );
  }

  Future<Map<String, dynamic>> createPosDraft(Map<String, Object?> draft) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      final request = Map<String, Object?>.from(draft)
        ..['location_id'] = location.id;
      return api.createPosDraft(current, request);
    });
  }

  Future<Map<String, dynamic>> updatePosDraft(
    int transactionId,
    Map<String, Object?> draft,
  ) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      final request = Map<String, Object?>.from(draft)
        ..['location_id'] = location.id;
      return api.updatePosDraft(current, transactionId, request);
    });
  }

  Future<Map<String, dynamic>> finalizePosDraft(
    int transactionId,
    Map<String, Object?> sale,
  ) {
    return _authorizedPosRequest((current) {
      final location = selectedWorkLocation;
      if (location == null) {
        throw StateError('A work location must be selected first.');
      }
      final request = Map<String, Object?>.from(sale)
        ..['location_id'] = location.id;
      return api.finalizePosDraft(current, transactionId, request);
    });
  }

  Future<Map<String, dynamic>> deletePosDraft(int transactionId) {
    return _authorizedPosRequest(
      (current) => api.deletePosDraft(current, transactionId),
    );
  }

  Future<Map<String, dynamic>> _authorizedPosRequest(
    Future<Map<String, dynamic>> Function(AuthSession current) request,
  ) async {
    var current = await _ensureFreshSession();
    try {
      return await request(current);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      current = await _refresh(current);
      return request(current);
    }
  }

  Future<void> logout() async {
    final current = session;
    Object? remoteError;
    if (current != null) {
      try {
        await api.logout(current);
      } on AuthNetworkException catch (error) {
        remoteError = error;
      } on AuthApiException catch (error) {
        if (error.statusCode != 401) {
          remoteError = error;
        }
      } on AuthTransportException catch (error) {
        remoteError = error;
      } on AuthProtocolException catch (error) {
        remoteError = error;
      }
    }

    await _clearLocalSession(clearPin: true);
    if (remoteError != null) {
      throw remoteError;
    }
  }

  Future<void> retryInitialization() => initialize();

  Future<void> _restore(AuthSession saved) async {
    try {
      final current = saved.accessExpiresAt.isAfter(_clock())
          ? await api.fetchSession(saved)
          : await api.refresh(saved);
      await _storeOnlineSession(current);
      return;
    } on AuthApiException catch (error) {
      if (error.statusCode == 401 && saved.accessExpiresAt.isAfter(_clock())) {
        try {
          final refreshed = await api.refresh(saved);
          await _storeOnlineSession(refreshed);
          return;
        } on AuthApiException catch (refreshError) {
          if (refreshError.statusCode == 401 ||
              refreshError.statusCode == 403) {
            await _clearLocalSession();
            notice = refreshError.message;
            return;
          }
          if (refreshError.statusCode < 500) {
            rethrow;
          }
        } on AuthNetworkException {
          await _restoreOfflineOrRequireLogin(saved);
          return;
        }
      } else if (error.statusCode == 401 || error.statusCode == 403) {
        await _clearLocalSession();
        notice = error.message;
        return;
      } else if (error.statusCode < 500) {
        rethrow;
      }
      await _restoreOfflineOrRequireLogin(saved);
    } on AuthNetworkException {
      await _restoreOfflineOrRequireLogin(saved);
    }
  }

  Future<AuthSession> _ensureFreshSession() async {
    final current = session;
    if (current == null) {
      throw StateError('No authenticated session is available.');
    }
    if (current.accessExpiresAt.isAfter(
      _clock().add(const Duration(seconds: 30)),
    )) {
      return current;
    }
    return _refresh(current);
  }

  Future<AuthSession> _refresh(AuthSession current) async {
    try {
      final refreshed = await api.refresh(current);
      await _storeOnlineSession(refreshed);
      return refreshed;
    } on AuthApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _clearLocalSession();
      }
      rethrow;
    }
  }

  Future<void> _storeOnlineSession(AuthSession current) async {
    await repository.saveSession(current);
    session = current;
    isOffline = false;
    isLocked = true;
    requiresPinSetup = !await pinService.hasPinForUser(current.userId);
    await _restoreWorkLocation(current);
  }

  Future<void> _restoreOfflineOrRequireLogin(AuthSession saved) async {
    final elapsed = _clock().difference(saved.lastValidatedLocalAt);
    if (!elapsed.isNegative &&
        elapsed <= Duration(days: saved.offlineGraceDays)) {
      session = saved;
      isOffline = true;
      isLocked = true;
      notice = null;
      requiresPinSetup = !await pinService.hasPinForUser(saved.userId);
      await _restoreWorkLocation(saved);
      return;
    }

    await _expireOfflineSession();
  }

  Future<void> _expireOfflineSession() async {
    await repository.clearSession();
    await repository.clearWorkLocation();
    session = null;
    selectedWorkLocation = null;
    isOffline = false;
    isLocked = true;
    requiresPinSetup = false;
    notice = 'offlineGraceExpired';
    notifyListeners();
  }

  Future<void> _clearLocalSession({bool clearPin = false}) async {
    _lockTimer?.cancel();
    await repository.clearSession();
    await repository.clearWorkLocation();
    if (clearPin) {
      await pinService.clear();
    }
    session = null;
    selectedWorkLocation = null;
    isOffline = false;
    isLocked = true;
    requiresPinSetup = false;
    notifyListeners();
  }

  Future<void> _restoreWorkLocation(AuthSession current) async {
    selectedWorkLocation = await repository.loadWorkLocation(current);
    if (selectedWorkLocation == null && current.locations.length == 1) {
      selectedWorkLocation = current.locations.single;
      await repository.saveWorkLocation(current, selectedWorkLocation!.id);
    }
  }

  void _unlock() {
    isLocked = false;
    notice = null;
    _scheduleLock();
    notifyListeners();
  }

  void _scheduleLock() {
    _lockTimer?.cancel();
    _lockTimer = Timer(_lockAfterInactivity, lock);
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    api.close();
    super.dispose();
  }
}

class AuthBiometricUnavailableException implements Exception {
  const AuthBiometricUnavailableException();

  @override
  String toString() => 'La biométrie n’est pas disponible sur cet appareil.';
}
