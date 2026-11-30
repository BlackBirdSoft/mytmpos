import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/server_diagnostics.dart';
import '../../../core/network/server_url_validator.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/diagnostic_result_tile.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({
    required this.controller,
    required this.diagnostics,
    required this.onOpenSettings,
    super.key,
  });

  final AppSettingsController controller;
  final ServerDiagnosticsService diagnostics;
  final VoidCallback onOpenSettings;

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  ServerDiagnosticsReport? _report;
  Object? _diagnosticError;
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _runDiagnostics();
  }

  Future<void> _runDiagnostics() async {
    final settings = widget.controller.settings;
    if (settings == null) {
      return;
    }

    setState(() {
      _isRunning = true;
      _diagnosticError = null;
    });
    try {
      final report = await widget.diagnostics.run(settings);
      if (mounted) {
        setState(() => _report = report);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _diagnosticError = error);
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = widget.controller.settings;
    final address = settings?.serverUrl;
    final configValid =
        address != null && ServerUrlValidator.parse(address) != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('diagnostics')),
        actions: [
          IconButton(
            tooltip: strings.text('settings'),
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                AppText(
                  strings.text('diagnostics'),
                  variant: AppTextVariant.display,
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    children: [
                      DiagnosticResultTile(
                        title: strings.text('serverConfiguration'),
                        result: DiagnosticCheck(
                          state: configValid
                              ? DiagnosticState.operational
                              : DiagnosticState.error,
                          messageKey: configValid
                              ? 'serverAddressValid'
                              : 'serverAddressInvalidDiagnostic',
                        ),
                      ),
                      if (_report case final report?) ...[
                        DiagnosticResultTile(
                          title: strings.text('network'),
                          result: report.network,
                          showTechnicalDetail: true,
                        ),
                        DiagnosticResultTile(
                          title: strings.text('serverAvailability'),
                          result: report.availability,
                          showTechnicalDetail: true,
                        ),
                        DiagnosticResultTile(
                          title: strings.text('apiCompatibility'),
                          result: report.compatibility,
                          showTechnicalDetail: true,
                        ),
                        DiagnosticResultTile(
                          title: strings.text('localStorage'),
                          result: report.storage,
                          showTechnicalDetail: true,
                        ),
                      ] else if (_isRunning) ...[
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(),
                        ),
                      ] else ...[
                        AppText(
                          strings.text('notChecked'),
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.68,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_diagnosticError != null) ...[
                  const SizedBox(height: 12),
                  DiagnosticResultTile(
                    title: strings.text('error'),
                    result: DiagnosticCheck(
                      state: DiagnosticState.error,
                      messageKey: 'diagnosticFailure',
                      technicalDetail: _diagnosticError.runtimeType.toString(),
                    ),
                    showTechnicalDetail: true,
                  ),
                ],
                const SizedBox(height: 8),
                ExpansionTile(
                  title: Text(strings.text('technicalInformation')),
                  children: [
                    ListTile(
                      title: Text(strings.text('appVersion')),
                      subtitle: Text(_report?.appVersion ?? '—'),
                    ),
                    ListTile(
                      title: Text(strings.text('platform')),
                      subtitle: Text(Platform.operatingSystem),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: strings.text(
                    _isRunning ? 'checking' : 'runDiagnostics',
                  ),
                  onPressed: _isRunning ? null : _runDiagnostics,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
