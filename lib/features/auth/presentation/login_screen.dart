import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/server_url_validator.dart';
import '../../../shared/widgets/app_brand_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.controller,
    required this.serverUrl,
    required this.notice,
    required this.onOpenDiagnostics,
    super.key,
  });

  final AuthSessionController controller;
  final String serverUrl;
  final String? notice;
  final VoidCallback onOpenDiagnostics;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  String? _error;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _error = null);
    try {
      await widget.controller.signIn(
        username: _usernameController.text,
        password: _passwordController.text,
      );
      if (mounted) {
        _passwordController.clear();
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthTransportException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    }
  }

  String? _noticeText(AppLocalizations strings) {
    if (widget.notice == null) {
      return null;
    }
    if (widget.notice == 'offlineGraceExpired') {
      return strings.text('offlineGraceExpired');
    }
    return widget.notice;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final configuredUrl = widget.serverUrl;
    final uri = ServerUrlValidator.parse(configuredUrl);
    final showHttpWarning = uri != null && uri.scheme == 'http';

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('authTitle')),
        actions: [
          IconButton(
            tooltip: strings.text('diagnostics'),
            onPressed: widget.onOpenDiagnostics,
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Center(child: AppBrandLogo(size: 120)),
                const SizedBox(height: 8),
                Text(
                  strings.text('authIntro'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                if (_noticeText(strings) case final notice?) ...[
                  _MessageCard(
                    message: notice,
                    color: theme.colorScheme.tertiary,
                  ),
                  const SizedBox(height: 12),
                ],
                if (showHttpWarning) ...[
                  _MessageCard(
                    message: strings.text('authHttpLocalWarning'),
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_error case final error?) ...[
                  _MessageCard(message: error, color: theme.colorScheme.error),
                  const SizedBox(height: 12),
                ],
                Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _usernameController,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          decoration: InputDecoration(
                            labelText: strings.text('username'),
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? strings.text('requiredField')
                              : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: strings.text('password'),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? strings.text('requiredField')
                              : null,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: widget.controller.isBusy
                                ? null
                                : _submit,
                            child: widget.controller.isBusy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(strings.text('signIn')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  configuredUrl,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    color: color.withValues(alpha: 0.12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Text(message, style: TextStyle(color: color)),
    ),
  );
}
