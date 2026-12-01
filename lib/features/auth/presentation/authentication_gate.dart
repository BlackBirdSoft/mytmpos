import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/server_diagnostics.dart';
import '../../../features/dashboard/data/pending_sales_repository.dart';
import '../../../features/dashboard/presentation/dashboard_screen.dart';
import '../../../features/diagnostics/presentation/diagnostics_screen.dart';
import '../../../features/products/data/product_catalog_repository.dart';
import '../../../features/pos/data/pos_local_repository.dart';
import '../../../features/pos/data/suspended_cart_repository.dart';
import '../../../features/pos/presentation/pos_screen.dart';
import '../../../features/settings/presentation/settings_screen.dart';
import 'login_screen.dart';
import 'pin_screens.dart';

class AuthenticationGate extends StatefulWidget {
  const AuthenticationGate({
    required this.settingsController,
    required this.diagnostics,
    required this.pendingSalesRepository,
    required this.productCatalogRepository,
    required this.posLocalRepository,
    required this.suspendedCartRepository,
    super.key,
  });

  final AppSettingsController settingsController;
  final ServerDiagnosticsService diagnostics;
  final PendingSalesRepository pendingSalesRepository;
  final ProductCatalogRepository productCatalogRepository;
  final PosLocalRepository posLocalRepository;
  final SuspendedCartRepository suspendedCartRepository;

  @override
  State<AuthenticationGate> createState() => _AuthenticationGateState();
}

class _AuthenticationGateState extends State<AuthenticationGate>
    with WidgetsBindingObserver {
  late final FlutterAuthSecretStorage _secretStorage =
      FlutterAuthSecretStorage();
  late final AuthSessionRepository _repository = AuthSessionRepository(
    storage: _secretStorage,
    serverUrl: widget.settingsController.settings!.serverUrl!,
  );
  late final AuthSessionController _controller = AuthSessionController(
    api: AuthApiService(
      serverUrl: widget.settingsController.settings!.serverUrl!,
    ),
    repository: _repository,
    pinService: AuthPinService(storage: _secretStorage),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  void _openDiagnostics() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DiagnosticsScreen(
          controller: widget.settingsController,
          diagnostics: widget.diagnostics,
          onOpenSettings: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(
                  controller: widget.settingsController,
                  diagnostics: widget.diagnostics,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _controller.recordActivity(),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.isLoading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (_controller.startupError != null) {
            return _StartupErrorScreen(
              error: _controller.startupError!,
              onRetry: _controller.retryInitialization,
              onOpenDiagnostics: _openDiagnostics,
            );
          }
          if (_controller.session == null) {
            return LoginScreen(
              controller: _controller,
              serverUrl: widget.settingsController.settings!.serverUrl!,
              notice: _controller.notice,
              onOpenDiagnostics: _openDiagnostics,
            );
          }
          if (_controller.requiresPinSetup) {
            return PinSetupScreen(controller: _controller);
          }
          if (_controller.isLocked) {
            return PinUnlockScreen(
              controller: _controller,
              onLogout: _controller.logout,
            );
          }
          return PosScreen(
            authController: _controller,
            pendingSalesRepository: widget.pendingSalesRepository,
            productCatalogRepository: widget.productCatalogRepository,
            posLocalRepository: widget.posLocalRepository,
            suspendedCartRepository: widget.suspendedCartRepository,
            onOpenDashboard: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DashboardScreen(
                    authController: _controller,
                    pendingSalesRepository: widget.pendingSalesRepository,
                    productCatalogRepository: widget.productCatalogRepository,
                    posLocalRepository: widget.posLocalRepository,
                    suspendedCartRepository: widget.suspendedCartRepository,
                    onOpenDiagnostics: _openDiagnostics,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    required this.error,
    required this.onRetry,
    required this.onOpenDiagnostics,
  });

  final Object error;
  final Future<void> Function() onRetry;
  final VoidCallback onOpenDiagnostics;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 44),
                const SizedBox(height: 16),
                Text(strings.text('authStorageError')),
                const SizedBox(height: 12),
                Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  child: Text(strings.text('retry')),
                ),
                TextButton(
                  onPressed: onOpenDiagnostics,
                  child: Text(strings.text('diagnostics')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
