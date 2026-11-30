import 'package:material_ui/material_ui.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/config/app_settings_repository.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/server_diagnostics.dart';
import '../../installation/presentation/regional_settings_screen.dart';
import '../../installation/presentation/server_configuration_screen.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.controller,
    required this.diagnostics,
    super.key,
  });

  final AppSettingsController controller;
  final ServerDiagnosticsService diagnostics;

  Future<void> _openServerConfiguration(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServerConfigurationScreen(
          controller: controller,
          diagnostics: diagnostics,
        ),
      ),
    );
  }

  Future<void> _openRegionalSettings(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegionalSettingsScreen(controller: controller),
      ),
    );
  }

  Future<void> _resetConfiguration(BuildContext context) async {
    final strings = AppLocalizations.of(context);
    final shouldReset = await showDialog<bool>(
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
    if (shouldReset != true) {
      return;
    }

    try {
      await controller.resetConfiguration();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on AppSettingsStorageException {
      if (context.mounted) {
        _showMessage(context, strings.text('storageFailed'));
      }
    } on Exception {
      if (context.mounted) {
        _showMessage(context, strings.text('resetFailure'));
      }
    }
  }

  Future<void> _resetApplication(BuildContext context) async {
    final strings = AppLocalizations.of(context);
    final confirmation = TextEditingController();
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(strings.text('resetApplication')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.text('resetApplicationWarning')),
              const SizedBox(height: 16),
              TextField(
                controller: confirmation,
                onChanged: (_) => setDialogState(() {}),
                decoration: InputDecoration(
                  labelText: strings.text('typeReset'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.text('cancel')),
            ),
            TextButton(
              onPressed: confirmation.text == 'RESET'
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              child: Text(strings.text('reset')),
            ),
          ],
        ),
      ),
    );
    confirmation.dispose();
    if (shouldReset != true) {
      return;
    }

    try {
      await controller.resetApplication();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on PendingOperationsException {
      if (context.mounted) {
        _showMessage(context, strings.text('resetBlocked'));
      }
    } on AppSettingsStorageException {
      if (context.mounted) {
        _showMessage(context, strings.text('storageFailed'));
      }
    } on Exception {
      if (context.mounted) {
        _showMessage(context, strings.text('resetFailure'));
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.text('settings'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        strings.text('serverConfiguration'),
                        variant: AppTextVariant.title,
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        label: strings.text('editServer'),
                        onPressed: () => _openServerConfiguration(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        strings.text('regionalSettings'),
                        variant: AppTextVariant.title,
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        label: strings.text('regionalSettings'),
                        onPressed: () => _openRegionalSettings(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () => _resetConfiguration(context),
                  child: Text(strings.text('resetConfiguration')),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _resetApplication(context),
                  child: Text(strings.text('resetApplication')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
