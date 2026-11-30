import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../features/company/presentation/company_screen.dart';

class AuthenticatedHomeScreen extends StatelessWidget {
  const AuthenticatedHomeScreen({
    required this.controller,
    required this.onOpenDiagnostics,
    super.key,
  });

  final AuthSessionController controller;
  final VoidCallback onOpenDiagnostics;

  Future<void> _logout(BuildContext context) async {
    try {
      await controller.logout();
    } on AuthNetworkException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).text('localLogoutComplete'),
            ),
          ),
        );
      }
    } on AuthApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on AuthProtocolException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on AuthTransportException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on AuthSessionStorageException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _openDevices(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceManagementScreen(controller: controller),
      ),
    );
  }

  void _openCompanyProfile(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompanyScreen(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = controller.session!;
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('authTitle')),
        actions: [
          IconButton(
            tooltip: strings.text('diagnostics'),
            onPressed: onOpenDiagnostics,
            icon: const Icon(Icons.info_outline),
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
                Text(
                  strings.text('authenticated'),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.fullName,
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(session.username),
                        const Divider(height: 26),
                        _InfoLine(
                          title: strings.text('company'),
                          value: session.businessName,
                        ),
                        const SizedBox(height: 10),
                        _InfoLine(
                          title: strings.text('workLocation'),
                          value:
                              controller.selectedWorkLocation?.name ??
                              strings.text('chooseWorkLocation'),
                        ),
                        const SizedBox(height: 10),
                        _InfoLine(
                          title: strings.text('subscription'),
                          value: strings.text(
                            session.subscriptionActive
                                ? 'subscriptionActive'
                                : 'subscriptionExpired',
                          ),
                          color: session.subscriptionActive
                              ? theme.colorScheme.primary
                              : theme.colorScheme.error,
                        ),
                        if (session.subscriptionExpiresAt
                            case final expiry?) ...[
                          const SizedBox(height: 4),
                          _InfoLine(
                            title: strings.text('subscriptionExpires'),
                            value: MaterialLocalizations.of(context)
                                .formatMediumDate(expiry.toLocal()),
                          ),
                        ],
                        const Divider(height: 26),
                        _InfoLine(
                          title: strings.text('permittedLocations'),
                          value: session.locations.isEmpty
                              ? strings.text('noLocations')
                              : session.locations
                                    .map((location) => location.name)
                                    .join(', '),
                        ),
                        const SizedBox(height: 10),
                        _InfoLine(
                          title: strings.text('permissions'),
                          value: session.permissions.contains('*')
                              ? strings.text('allPermissions')
                              : '${session.permissions.length}',
                        ),
                      ],
                    ),
                  ),
                ),
                if (controller.isOffline) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: theme.colorScheme.tertiary.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(strings.text('offlineSession')),
                    ),
                  ),
                ],
                if (!session.subscriptionActive) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: theme.colorScheme.error.withValues(alpha: 0.1),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(strings.text('subscriptionRestriction')),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => _openCompanyProfile(context),
                  icon: const Icon(Icons.business_outlined),
                  label: Text(strings.text('companyProfile')),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => _openDevices(context),
                  icon: const Icon(Icons.devices_outlined),
                  label: Text(strings.text('manageDevices')),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: controller.lock,
                  icon: const Icon(Icons.lock_outline),
                  label: Text(strings.text('lock')),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => _logout(context),
                  icon: const Icon(Icons.logout),
                  label: Text(strings.text('signOut')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.title, required this.value, this.color});

  final String title;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Text(title)),
      const SizedBox(width: 14),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ),
    ],
  );
}

class DeviceManagementScreen extends StatefulWidget {
  const DeviceManagementScreen({required this.controller, super.key});

  final AuthSessionController controller;

  @override
  State<DeviceManagementScreen> createState() => _DeviceManagementScreenState();
}

class _DeviceManagementScreenState extends State<DeviceManagementScreen> {
  List<AuthorizedDevice>? _devices;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final devices = await widget.controller.loadDevices();
      if (mounted) {
        setState(() => _devices = devices);
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _revoke(int id, bool isCurrent) async {
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.text('revokeDevice')),
        content: Text(strings.text('revokeDeviceConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.text('revokeDevice')),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    try {
      await widget.controller.revokeDevice(id);
      if (!mounted) {
        return;
      }
      if (isCurrent) {
        Navigator.of(context).pop();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.text('deviceRevokedSuccess'))),
      );
      await _load();
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final devices = _devices;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('manageDevices'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error.toString(), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _load,
                        child: Text(strings.text('retry')),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(strings.text('devicesHelp')),
                  const SizedBox(height: 12),
                  for (final device in devices ?? [])
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.smartphone),
                        title: Text(device.name),
                        subtitle: Text(
                          [
                            device.user,
                            device.platform,
                            if (device.isCurrent) strings.text('deviceCurrent'),
                            if (device.revokedAt != null)
                              strings.text('deviceRevoked'),
                          ].join(' • '),
                        ),
                        trailing: device.canRevoke
                            ? IconButton(
                                tooltip: strings.text('revokeDevice'),
                                onPressed: () =>
                                    _revoke(device.id, device.isCurrent),
                                icon: const Icon(Icons.block_outlined),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
