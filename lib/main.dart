import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app/app_settings_controller.dart';
import 'core/auth/auth_secure_storage.dart';
import 'core/config/app_settings_repository.dart';
import 'core/localization/app_localizations.dart';
import 'core/network/server_diagnostics.dart';
import 'features/dashboard/presentation/home_screen.dart';
import 'features/dashboard/data/pending_sales_repository.dart';
import 'features/products/data/product_catalog_repository.dart';
import 'features/pos/data/pos_local_repository.dart';
import 'features/pos/data/suspended_cart_repository.dart';
import 'features/installation/presentation/server_configuration_screen.dart';
import 'features/auth/presentation/authentication_gate.dart';
import 'app/theme/app_theme.dart';
import 'shared/widgets/app_button.dart';
import 'shared/widgets/app_text.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late final AppSettingsRepository _settingsRepository =
      SharedPreferencesAppSettingsRepository();
  late final FlutterAuthSecretStorage _secureStorage =
      FlutterAuthSecretStorage();
  late final PendingSalesRepository _pendingSalesRepository =
      PendingSalesRepository(storage: _secureStorage);
  late final ProductCatalogRepository _productCatalogRepository =
      ProductCatalogRepository(storage: _secureStorage);
  late final PosLocalRepository _posLocalRepository = PosLocalRepository(
    storage: _secureStorage,
  );
  late final SuspendedCartRepository _suspendedCartRepository =
      SuspendedCartRepository(storage: _secureStorage);
  late final AppSettingsController _controller = AppSettingsController(
    repository: _settingsRepository,
    resetCoordinator: CompositeBusinessDataResetCoordinator([
      _pendingSalesRepository,
      _productCatalogRepository,
      _posLocalRepository,
      _suspendedCartRepository,
    ]),
  );
  late final ServerDiagnosticsService _diagnostics = ServerDiagnosticsService(
    settingsRepository: _settingsRepository,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.initialize());
  }

  @override
  void dispose() {
    _controller.dispose();
    _diagnostics.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final settings = _controller.settings;
        return MaterialApp(
          title: 'MyTMPOS',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          locale: Locale(settings?.languageCode ?? 'fr'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: _controller.isLoading
              ? const _AppLoadingScreen()
              : _controller.initializationError != null
              ? _StorageErrorScreen(
                  onRetry: _controller.initialize,
                  onResetConfiguration: _controller.resetConfiguration,
                )
              : _ApplicationHome(
                  controller: _controller,
                  diagnostics: _diagnostics,
                  pendingSalesRepository: _pendingSalesRepository,
                  productCatalogRepository: _productCatalogRepository,
                  posLocalRepository: _posLocalRepository,
                  suspendedCartRepository: _suspendedCartRepository,
                ),
        );
      },
    );
  }
}

class _ApplicationHome extends StatelessWidget {
  const _ApplicationHome({
    required this.controller,
    required this.diagnostics,
    required this.pendingSalesRepository,
    required this.productCatalogRepository,
    required this.posLocalRepository,
    required this.suspendedCartRepository,
  });

  final AppSettingsController controller;
  final ServerDiagnosticsService diagnostics;
  final PendingSalesRepository pendingSalesRepository;
  final ProductCatalogRepository productCatalogRepository;
  final PosLocalRepository posLocalRepository;
  final SuspendedCartRepository suspendedCartRepository;

  @override
  Widget build(BuildContext context) {
    if (controller.settings?.serverUrl == null) {
      return HomeScreen(
        onStartConfiguration: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ServerConfigurationScreen(
                controller: controller,
                diagnostics: diagnostics,
                initialSetup: true,
              ),
            ),
          );
        },
      );
    }

    return AuthenticationGate(
      key: ValueKey(controller.settings!.serverUrl),
      settingsController: controller,
      diagnostics: diagnostics,
      pendingSalesRepository: pendingSalesRepository,
      productCatalogRepository: productCatalogRepository,
      posLocalRepository: posLocalRepository,
      suspendedCartRepository: suspendedCartRepository,
    );
  }
}

class _AppLoadingScreen extends StatelessWidget {
  const _AppLoadingScreen();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _StorageErrorScreen extends StatelessWidget {
  const _StorageErrorScreen({
    required this.onRetry,
    required this.onResetConfiguration,
  });

  final VoidCallback onRetry;
  final Future<void> Function() onResetConfiguration;

  Future<void> _confirmReset(BuildContext context) async {
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.text('resetConfiguration')),
        content: Text(strings.text('resetConfigurationWarning')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.text('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.text('reset')),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    try {
      await onResetConfiguration();
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.text('storageFailed'))));
      }
    }
  }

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
                AppText(
                  strings.text('storageStartupError'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                AppButton(label: strings.text('retry'), onPressed: onRetry),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _confirmReset(context),
                  child: Text(strings.text('resetConfiguration')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
