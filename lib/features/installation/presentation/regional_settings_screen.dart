import 'package:material_ui/material_ui.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/config/app_settings.dart';
import '../../../core/config/app_settings_repository.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';

class RegionalSettingsScreen extends StatefulWidget {
  const RegionalSettingsScreen({
    required this.controller,
    this.initialSetup = false,
    super.key,
  });

  final AppSettingsController controller;
  final bool initialSetup;

  @override
  State<RegionalSettingsScreen> createState() => _RegionalSettingsScreenState();
}

class _RegionalSettingsScreenState extends State<RegionalSettingsScreen> {
  late String _languageCode;
  late String _currencyCode;
  late String _datePattern;
  late String _decimalSeparator;
  late String _thousandsSeparator;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final settings = widget.controller.settings ?? const AppSettings();
    _languageCode = settings.languageCode;
    _currencyCode = settings.currencyCode;
    _datePattern = settings.datePattern;
    _decimalSeparator = settings.decimalSeparator;
    _thousandsSeparator = settings.thousandsSeparator;
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await widget.controller.saveRegionalSettings(
        languageCode: _languageCode,
        currencyCode: _currencyCode,
        datePattern: _datePattern,
        decimalSeparator: _decimalSeparator,
        thousandsSeparator: _thousandsSeparator,
      );
      if (!mounted) {
        return;
      }
      if (widget.initialSetup) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        Navigator.of(context).pop();
      }
    } on AppSettingsStorageException {
      if (mounted) {
        _showError('storageFailed');
      }
    } on FormatException {
      if (mounted) {
        _showError('storageFailed');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showError(String key) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).text(key))),
    );
  }

  String _separatorLabel(AppLocalizations strings, String separator) =>
      switch (separator) {
        ',' => strings.text('separatorComma'),
        '.' => strings.text('separatorDot'),
        _ => strings.text('separatorSpace'),
      };

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.text('regionalSettings'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _languageCode,
                  decoration: InputDecoration(
                    labelText: strings.text('language'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'fr',
                      child: Text(strings.text('french')),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _languageCode = value ?? _languageCode),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _currencyCode,
                  decoration: InputDecoration(
                    labelText: strings.text('currency'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'XAF',
                      child: Text(strings.text('currencyXaf')),
                    ),
                    DropdownMenuItem(
                      value: 'EUR',
                      child: Text(strings.text('currencyEur')),
                    ),
                    DropdownMenuItem(
                      value: 'USD',
                      child: Text(strings.text('currencyUsd')),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _currencyCode = value ?? _currencyCode),
                ),
                const SizedBox(height: 8),
                AppText(strings.text('currencyDisplayOnly')),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _datePattern,
                  decoration: InputDecoration(
                    labelText: strings.text('dateFormat'),
                    border: const OutlineInputBorder(),
                  ),
                  items: AppSettings.supportedDatePatterns
                      .map(
                        (pattern) => DropdownMenuItem(
                          value: pattern,
                          child: Text(pattern),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _datePattern = value ?? _datePattern),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _decimalSeparator,
                  decoration: InputDecoration(
                    labelText: strings.text('decimalSeparator'),
                    border: const OutlineInputBorder(),
                  ),
                  items: AppSettings.supportedSeparators
                      .where((separator) => separator != _thousandsSeparator)
                      .map(
                        (separator) => DropdownMenuItem(
                          value: separator,
                          child: Text(_separatorLabel(strings, separator)),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(
                    () => _decimalSeparator = value ?? _decimalSeparator,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _thousandsSeparator,
                  decoration: InputDecoration(
                    labelText: strings.text('thousandsSeparator'),
                    border: const OutlineInputBorder(),
                  ),
                  items: AppSettings.supportedSeparators
                      .where((separator) => separator != _decimalSeparator)
                      .map(
                        (separator) => DropdownMenuItem(
                          value: separator,
                          child: Text(_separatorLabel(strings, separator)),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(
                    () => _thousandsSeparator = value ?? _thousandsSeparator,
                  ),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: strings.text(
                    _isSaving
                        ? 'checking'
                        : widget.initialSetup
                        ? 'finish'
                        : 'save',
                  ),
                  onPressed: _isSaving ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
