import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/localization/app_localizations.dart';

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({required this.controller, super.key});

  final AuthSessionController controller;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final _pinController = TextEditingController();
  final _confirmationController = TextEditingController();
  String? _error;
  bool _enableBiometrics = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _isSaving = true;
    });
    try {
      await widget.controller.setPin(
        pin: _pinController.text,
        confirmation: _confirmationController.text,
        enableBiometrics: _enableBiometrics,
      );
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthBiometricUnavailableException catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final session = widget.controller.session!;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('pinSetupTitle'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  strings.text('pinSetupDescription'),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                Text(session.fullName),
                const SizedBox(height: 24),
                _PinField(
                  controller: _pinController,
                  label: strings.text('pinLabel'),
                ),
                const SizedBox(height: 14),
                _PinField(
                  controller: _confirmationController,
                  label: strings.text('pinConfirm'),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enableBiometrics,
                  onChanged: (value) =>
                      setState(() => _enableBiometrics = value ?? false),
                  title: Text(strings.text('enableBiometrics')),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _isSaving ? null : _submit,
                  child: _isSaving
                      ? const CircularProgressIndicator()
                      : Text(strings.text('save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PinUnlockScreen extends StatefulWidget {
  const PinUnlockScreen({
    required this.controller,
    required this.onLogout,
    super.key,
  });

  final AuthSessionController controller;
  final Future<void> Function() onLogout;

  @override
  State<PinUnlockScreen> createState() => _PinUnlockScreenState();
}

class _PinUnlockScreenState extends State<PinUnlockScreen> {
  final _pinController = TextEditingController();
  String? _error;
  bool _canUseBiometrics = false;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadBiometrics();
  }

  Future<void> _loadBiometrics() async {
    try {
      final available = await widget.controller.canUnlockBiometrically();
      if (mounted) {
        setState(() => _canUseBiometrics = available);
      }
    } on LocalAuthException {
      if (mounted) {
        setState(() => _canUseBiometrics = false);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    }
  }

  Future<void> _submitPin() async {
    setState(() {
      _error = null;
      _isBusy = true;
    });
    try {
      final result = await widget.controller.unlockWithPin(_pinController.text);
      if (!mounted || result == PinVerification.accepted) {
        return;
      }
      setState(() {
        _error = switch (result) {
          PinVerification.locked => AppLocalizations.of(
            context,
          ).text('pinLocked'),
          PinVerification.setupRequired => AppLocalizations.of(
            context,
          ).text('pinSetupRequired'),
          PinVerification.rejected => AppLocalizations.of(
            context,
          ).text('wrongPin'),
          PinVerification.accepted => null,
        };
        _pinController.clear();
      });
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _unlockBiometrically() async {
    setState(() {
      _error = null;
      _isBusy = true;
    });
    try {
      final unlocked = await widget.controller.unlockWithBiometrics();
      if (!unlocked && mounted) {
        setState(
          () => _error = AppLocalizations.of(context).text('biometricFailed'),
        );
      }
    } on LocalAuthException catch (error) {
      if (mounted) {
        setState(() => _error = error.code.name);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _logout() async {
    try {
      await widget.onLogout();
    } on AuthNetworkException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).text('localLogoutComplete'),
            ),
          ),
        );
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on AuthTransportException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final session = widget.controller.session!;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  strings.text('pinUnlockTitle'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(session.fullName, textAlign: TextAlign.center),
                if (widget.controller.isOffline) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(strings.text('offlineSession')),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _PinField(
                  controller: _pinController,
                  label: strings.text('pinLabel'),
                  onSubmitted: (_) => _submitPin(),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 10),
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _isBusy ? null : _submitPin,
                  child: Text(strings.text('unlock')),
                ),
                if (_canUseBiometrics) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _unlockBiometrically,
                    icon: const Icon(Icons.fingerprint),
                    label: Text(strings.text('biometricUnlock')),
                  ),
                ],
                TextButton(
                  onPressed: _isBusy ? null : _logout,
                  child: Text(strings.text('signOut')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinField extends StatelessWidget {
  const _PinField({
    required this.controller,
    required this.label,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    obscureText: true,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    textInputAction: TextInputAction.done,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: const Icon(Icons.pin_outlined),
    ),
  );
}
