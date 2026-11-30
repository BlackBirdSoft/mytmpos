import 'package:flutter/foundation.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../data/pending_sales_repository.dart';
import '../domain/dashboard_models.dart';

enum DashboardConnectionState { unknown, connected, unavailable }

class DashboardController extends ChangeNotifier {
  DashboardController({
    required this.authController,
    required this.localRepository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthSessionController authController;
  final PendingSalesRepository localRepository;
  final DateTime Function() _clock;

  DashboardSnapshot? serverSnapshot;
  DashboardSnapshotCache? cachedSnapshot;
  LocalDashboardSummary? localSummary;
  DashboardConnectionState connectionState = DashboardConnectionState.unknown;
  bool isLoading = false;
  String? serverError;
  String? localError;
  DateTime? lastSuccessfulSyncAt;

  DashboardSnapshot? get visibleServerSnapshot =>
      serverSnapshot ?? cachedSnapshot?.snapshot;

  DateTime? get lastSyncedAt =>
      cachedSnapshot?.lastSyncedAt ?? lastSuccessfulSyncAt;

  bool get isShowingCachedData =>
      serverSnapshot == null && cachedSnapshot != null;

  Future<void> load() async {
    final session = authController.session;
    final location = authController.selectedWorkLocation;
    if (session == null || location == null) {
      serverSnapshot = null;
      cachedSnapshot = null;
      localSummary = null;
      lastSuccessfulSyncAt = null;
      connectionState = DashboardConnectionState.unknown;
      serverError = null;
      localError = null;
      notifyListeners();
      return;
    }

    isLoading = true;
    serverError = null;
    localError = null;
    connectionState = DashboardConnectionState.unknown;
    serverSnapshot = null;
    cachedSnapshot = null;
    lastSuccessfulSyncAt = null;
    notifyListeners();

    try {
      localSummary = await localRepository.summarize(session, location.id);
    } on AuthSessionStorageException catch (error) {
      localError = error.message;
    }

    try {
      final response = await authController.fetchDashboard();
      final snapshot = DashboardSnapshot.fromJson(response);
      final syncedAt = _clock();
      if (snapshot.locationId != location.id) {
        throw const FormatException(
          'Le serveur a répondu avec un autre emplacement.',
        );
      }
      serverSnapshot = snapshot;
      lastSuccessfulSyncAt = syncedAt;
      connectionState = DashboardConnectionState.connected;
      try {
        await localRepository.saveSnapshot(
          session,
          location.id,
          snapshot,
          syncedAt,
        );
        cachedSnapshot = DashboardSnapshotCache(
          snapshot: snapshot,
          lastSyncedAt: syncedAt,
        );
      } on AuthSessionStorageException catch (error) {
        localError ??= error.message;
      }
    } on AuthNetworkException catch (error) {
      connectionState = DashboardConnectionState.unavailable;
      serverError = error.message;
      await _loadCachedSnapshot(session, location.id);
    } on AuthTransportException catch (error) {
      connectionState = DashboardConnectionState.unavailable;
      serverError = error.message;
      await _loadCachedSnapshot(session, location.id);
    } on AuthApiException catch (error) {
      connectionState = DashboardConnectionState.unavailable;
      serverError = error.message;
      if (error.statusCode >= 500) {
        await _loadCachedSnapshot(session, location.id);
      }
    } on AuthProtocolException catch (error) {
      connectionState = DashboardConnectionState.unavailable;
      serverError = error.message;
    } on FormatException catch (error) {
      connectionState = DashboardConnectionState.unavailable;
      serverError = error.message;
    } on AuthSessionStorageException catch (error) {
      localError ??= error.message;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadCachedSnapshot(AuthSession session, int locationId) async {
    try {
      cachedSnapshot = await localRepository.loadSnapshot(session, locationId);
      lastSuccessfulSyncAt = cachedSnapshot?.lastSyncedAt;
    } on AuthSessionStorageException catch (error) {
      localError ??= error.message;
    }
  }
}
