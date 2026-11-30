import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/localization/app_localizations.dart';

class CompanyScreen extends StatefulWidget {
  const CompanyScreen({required this.controller, super.key});

  final AuthSessionController controller;

  @override
  State<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends State<CompanyScreen> {
  bool _isSelectingLocation = false;
  Object? _locationError;

  Future<void> _selectLocation(AuthLocation location) async {
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.text('changeWorkLocation')),
        content: Text(
          strings
              .text('confirmWorkLocationChange')
              .replaceFirst('{location}', location.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.text('confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _isSelectingLocation = true;
      _locationError = null;
    });
    try {
      await widget.controller.selectWorkLocation(location.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.text('workLocationChanged'))),
        );
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _locationError = error.message);
      }
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() => _locationError = error.message);
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() => _locationError = error.message);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _locationError = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isSelectingLocation = false);
      }
    }
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _info(BuildContext context, String label, String? value) {
    if (value == null || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _locationSubtitle(AppLocalizations strings, AuthLocation location) {
    final details = [
      if (location.code?.isNotEmpty == true)
        '${strings.text('locationCode')}: ${location.code}',
      if (location.address?.isNotEmpty == true) location.address!,
      if (location.phone?.isNotEmpty == true) location.phone!,
      if (location.email?.isNotEmpty == true) location.email!,
    ];
    return details.isEmpty ? null : Text(details.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = widget.controller.session!;
    final locations = session.locations;
    final selectedLocation = widget.controller.selectedWorkLocation;

    return Scaffold(
      appBar: AppBar(title: Text(strings.text('companyProfile'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section(
              context,
              title: strings.text('cashierProfile'),
              children: [
                _info(context, strings.text('fullName'), session.fullName),
                _info(context, strings.text('username'), session.username),
                _info(context, strings.text('email'), session.userEmail),
                _info(context, strings.text('phone'), session.userPhone),
              ],
            ),
            _section(
              context,
              title: strings.text('company'),
              children: [
                _info(
                  context,
                  strings.text('companyName'),
                  session.businessName,
                ),
                _info(
                  context,
                  strings.text('currency'),
                  [
                        session.businessCurrencyName,
                        session.businessCurrencyCode,
                        session.businessCurrencySymbol,
                      ]
                      .whereType<String>()
                      .where((value) => value.isNotEmpty)
                      .join(' · '),
                ),
                _info(
                  context,
                  strings.text('timeZone'),
                  session.businessTimeZone,
                ),
              ],
            ),
            _section(
              context,
              title: strings.text('subscription'),
              children: [
                _info(
                  context,
                  strings.text('status'),
                  strings.text(
                    session.subscriptionActive
                        ? 'subscriptionActive'
                        : 'subscriptionExpired',
                  ),
                ),
                if (session.subscriptionExpiresAt != null)
                  _info(
                    context,
                    strings.text('subscriptionExpires'),
                    MaterialLocalizations.of(context).formatMediumDate(
                      session.subscriptionExpiresAt!.toLocal(),
                    ),
                  ),
                if (!session.subscriptionActive)
                  Text(
                    strings.text('subscriptionRestriction'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ),
            _section(
              context,
              title: strings.text('workLocation'),
              children: [
                if (widget.controller.isOffline)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(strings.text('locationChangeNeedsNetwork')),
                  ),
                if (locations.isEmpty)
                  Text(strings.text('noLocations'))
                else
                  for (final location in locations)
                    Card(
                      child: ListTile(
                        title: Text(location.name),
                        subtitle: _locationSubtitle(strings, location),
                        trailing: selectedLocation?.id == location.id
                            ? Icon(
                                Icons.check_circle,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap:
                            widget.controller.isOffline ||
                                _isSelectingLocation ||
                                selectedLocation?.id == location.id
                            ? null
                            : () => _selectLocation(location),
                      ),
                    ),
                if (_isSelectingLocation)
                  const Center(child: CircularProgressIndicator()),
                if (_locationError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _locationError.toString(),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
            _section(
              context,
              title: strings.text('accessRights'),
              children: [
                _info(
                  context,
                  strings.text('permissions'),
                  session.permissions.contains('*')
                      ? strings.text('allPermissions')
                      : strings
                            .text('permissionCount')
                            .replaceFirst(
                              '{count}',
                              '${session.permissions.length}',
                            ),
                ),
                if (session.permissions.isNotEmpty)
                  Text(
                    session.permissions
                        .where((permission) => permission != '*')
                        .join(', '),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
