import 'package:material_ui/material_ui.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/config/app_settings_repository.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/server_diagnostics.dart';
import '../../../core/network/server_url_validator.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/diagnostic_result_tile.dart';
import 'regional_settings_screen.dart';

class ServerConfigurationScreen extends StatefulWidget {
  const ServerConfigurationScreen({
    required this.controller,
    required this.diagnostics,
    this.initialSetup = false,
    super.key,
  });

  final AppSettingsController controller;
  final ServerDiagnosticsService diagnostics;
  final bool initialSetup;

  @override
  State<ServerConfigurationScreen> createState() =>
      _ServerConfigurationScreenState();
}

class _ServerConfigurationScreenState extends State<ServerConfigurationScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  ServerDiagnosticsReport? _report;
  bool _isWorking = false;
  String? _errorKey;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: widget.controller.settings?.serverUrl ?? '',
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final strings = AppLocalizations.of(context);
    final uri = ServerUrlValidator.parse(_urlController.text)!;
    final currentUrl = widget.controller.settings?.serverUrl;
    if (!widget.initialSetup && currentUrl != uri.toString()) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.text('confirmServerChangeTitle')),
          content: Text(strings.text('confirmServerChange')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.text('cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.text('continue')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }

    setState(() {
      _isWorking = true;
      _errorKey = null;
    });

    try {
      await widget.controller.saveServerUrl(uri.toString());
      final report = await widget.diagnostics.checkServer(uri);
      if (mounted) {
        setState(() => _report = report);
      }
    } on AppSettingsStorageException {
      if (mounted) {
        setState(() => _errorKey = 'storageFailed');
      }
    } on FormatException {
      if (mounted) {
        setState(() => _errorKey = 'invalidUrl');
      }
    } finally {
      if (mounted) {
        setState(() => _isWorking = false);
      }
    }

    if (mounted && _errorKey == null && _report != null) {
      final allChecksPassed =
          _report!.availability.state == DiagnosticState.operational &&
          _report!.compatibility.state == DiagnosticState.operational;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.text(
              allChecksPassed
                  ? 'settingsSaved'
                  : 'serverSavedEvenIfUnavailable',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _continue() async {
    if (widget.initialSetup) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RegionalSettingsScreen(
            controller: widget.controller,
            initialSetup: true,
          ),
        ),
      );
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.text('serverSetup'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    strings.text('serverUrlHelp'),
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                  const SizedBox(height: 18),
                  Form(
                    key: _formKey,
                    child: TextFormField(
                      controller: _urlController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enableSuggestions: false,
                      enabled: !_isWorking,
                      onChanged: (_) => setState(() => _report = null),
                      decoration: InputDecoration(
                        labelText: strings.text('serverUrl'),
                        hintText: strings.text('serverUrlHint'),
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          ServerUrlValidator.parse(value ?? '') == null
                          ? strings.text('invalidUrl')
                          : null,
                    ),
                  ),
                  if (_urlController.text.trim().toLowerCase().startsWith(
                    'http://',
                  )) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      child: AppText(
                        strings.text('localHttpWarning'),
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AppButton(
                    label: strings.text(
                      _isWorking
                          ? 'checking'
                          : _report == null
                          ? 'saveAndTest'
                          : 'testAgain',
                    ),
                    onPressed: _isWorking ? null : _saveAndTest,
                  ),
                  if (_errorKey != null) ...[
                    const SizedBox(height: 12),
                    AppText(
                      strings.text(_errorKey!),
                      color: theme.colorScheme.error,
                    ),
                  ],
                  if (_report case final report?) ...[
                    const SizedBox(height: 20),
                    AppCard(
                      child: Column(
                        children: [
                          DiagnosticResultTile(
                            title: strings.text('network'),
                            result: report.network,
                          ),
                          DiagnosticResultTile(
                            title: strings.text('serverAvailability'),
                            result: report.availability,
                          ),
                          DiagnosticResultTile(
                            title: strings.text('apiCompatibility'),
                            result: report.compatibility,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppText(
                      strings.text('serverSavedEvenIfUnavailable'),
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.68,
                      ),
                    ),
                  ],
                  if (_report != null) ...[
                    const SizedBox(height: 22),
                    AppButton(
                      label: strings.text(
                        widget.initialSetup ? 'continue' : 'save',
                      ),
                      onPressed: _continue,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
