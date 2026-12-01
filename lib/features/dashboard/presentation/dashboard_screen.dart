import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/presentation/authenticated_home_screen.dart';
import '../../company/presentation/company_screen.dart';
import '../../products/data/product_catalog_repository.dart';
import '../../products/presentation/product_catalog_screen.dart';
import '../../pos/data/pos_local_repository.dart';
import '../../pos/data/suspended_cart_repository.dart';
import '../../pos/presentation/pos_screen.dart';
import '../application/dashboard_controller.dart';
import '../data/pending_sales_repository.dart';
import '../domain/dashboard_models.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.authController,
    required this.pendingSalesRepository,
    required this.productCatalogRepository,
    required this.posLocalRepository,
    required this.suspendedCartRepository,
    required this.onOpenDiagnostics,
    super.key,
  });

  final AuthSessionController authController;
  final PendingSalesRepository pendingSalesRepository;
  final ProductCatalogRepository productCatalogRepository;
  final PosLocalRepository posLocalRepository;
  final SuspendedCartRepository suspendedCartRepository;
  final VoidCallback onOpenDiagnostics;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardController _dashboardController = DashboardController(
    authController: widget.authController,
    localRepository: widget.pendingSalesRepository,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_dashboardController.load());
  }

  @override
  void dispose() {
    _dashboardController.dispose();
    super.dispose();
  }

  Future<void> _openCompanyProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CompanyScreen(controller: widget.authController),
      ),
    );
    if (mounted) {
      await _dashboardController.load();
    }
  }

  void _openAccount() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AuthenticatedHomeScreen(
          controller: widget.authController,
          onOpenDiagnostics: widget.onOpenDiagnostics,
        ),
      ),
    );
  }

  void _openProductCatalog() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProductCatalogScreen(
          authController: widget.authController,
          repository: widget.productCatalogRepository,
        ),
      ),
    );
  }

  Future<void> _openPos() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PosScreen(
          authController: widget.authController,
          pendingSalesRepository: widget.pendingSalesRepository,
          productCatalogRepository: widget.productCatalogRepository,
          posLocalRepository: widget.posLocalRepository,
          suspendedCartRepository: widget.suspendedCartRepository,
        ),
      ),
    );
    if (mounted) {
      await _dashboardController.load();
    }
  }

  String _formatAmount(double amount, AuthSession session) {
    final symbol = session.businessCurrencySymbol;
    final code = session.businessCurrencyCode;
    final currency = symbol != null && symbol.isNotEmpty
        ? symbol
        : code != null && code.isNotEmpty
        ? code
        : '';
    return currency.isEmpty
        ? amount.toStringAsFixed(2)
        : '${amount.toStringAsFixed(2)} $currency';
  }

  String _formatDateTime(BuildContext context, DateTime value) {
    final local = value.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$date · $time';
  }

  Widget _metric(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    String? caption,
    Color? color,
  }) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color ?? theme.colorScheme.primary),
              const SizedBox(height: 10),
              Text(label, style: theme.textTheme.labelLarge),
              const SizedBox(height: 5),
              Text(value, style: theme.textTheme.titleLarge),
              if (caption != null) ...[
                const SizedBox(height: 3),
                Text(caption, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, {String? subtitle}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _statusBanner(
    BuildContext context,
    AppLocalizations strings,
    DashboardController controller,
  ) {
    final theme = Theme.of(context);
    final connected =
        controller.connectionState == DashboardConnectionState.connected;
    final unavailable =
        controller.connectionState == DashboardConnectionState.unavailable;
    final color = connected
        ? theme.colorScheme.primary
        : unavailable
        ? theme.colorScheme.error
        : theme.colorScheme.secondary;
    final stateText = strings.text(
      connected
          ? 'dashboardServerConnected'
          : unavailable
          ? 'dashboardServerUnavailable'
          : 'dashboardCheckingConnection',
    );
    final lastSync = controller.lastSyncedAt;

    return Card(
      color: color.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              connected
                  ? Icons.cloud_done_outlined
                  : unavailable
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_sync_outlined,
              color: color,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stateText,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    lastSync == null
                        ? strings.text('dashboardNeverSynced')
                        : '${strings.text('dashboardLastSync')}: ${_formatDateTime(context, lastSync)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (controller.isLoading)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }

  String _alertText(AppLocalizations strings, DashboardAlert alert) {
    switch (alert.code) {
      case 'cash_register_closed':
        return strings.text('dashboardAlertCashRegisterClosed');
      case 'subscription_inactive':
        return strings.text('dashboardAlertSubscription');
      case 'low_stock':
        return strings
            .text('dashboardAlertLowStock')
            .replaceFirst('{count}', '${alert.count ?? 0}');
      default:
        return strings.text('dashboardAlertImportant');
    }
  }

  String _paymentMethodLabel(AppLocalizations strings, String method) {
    switch (method) {
      case 'cash':
        return strings.text('paymentCash');
      case 'card':
        return strings.text('paymentCard');
      case 'cheque':
        return strings.text('paymentCheque');
      case 'bank_transfer':
        return strings.text('paymentBankTransfer');
      case 'other':
        return strings.text('paymentOther');
      default:
        return method;
    }
  }

  Widget _noLocation(BuildContext context, AppLocalizations strings) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.store_mall_directory_outlined, size: 44),
            const SizedBox(height: 12),
            Text(
              strings.text('dashboardChooseLocation'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _openCompanyProfile,
              icon: const Icon(Icons.location_on_outlined),
              label: Text(strings.text('chooseWorkLocation')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _localSalesSection(
    BuildContext context,
    AppLocalizations strings,
    AuthSession session,
    LocalDashboardSummary? summary,
    String? error,
  ) {
    final theme = Theme.of(context);
    if (error != null) {
      return Card(
        color: theme.colorScheme.error.withValues(alpha: 0.08),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text('${strings.text('dashboardLocalUnavailable')}: $error'),
        ),
      );
    }
    if (summary == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          strings.text('dashboardLocalData'),
          subtitle: strings.text('dashboardNotServerConfirmed'),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _metric(
              context,
              icon: Icons.sync_problem_outlined,
              label: strings.text('dashboardPendingSales'),
              value: '${summary.pendingCount}',
              color: summary.pendingCount > 0
                  ? theme.colorScheme.tertiary
                  : null,
            ),
            _metric(
              context,
              icon: Icons.payments_outlined,
              label: strings.text('dashboardPendingAmount'),
              value: _formatAmount(summary.pendingAmount, session),
            ),
            _metric(
              context,
              icon: Icons.inventory_2_outlined,
              label: strings.text('dashboardPendingProducts'),
              value: summary.pendingProductUnits.toStringAsFixed(0),
            ),
            _metric(
              context,
              icon: Icons.today_outlined,
              label: strings.text('dashboardLocalSalesToday'),
              value: '${summary.todaySales}',
              caption:
                  '${_formatAmount(summary.todayAmount, session)} · ${summary.todayProductUnits.toStringAsFixed(0)} ${strings.text('dashboardUnits')}',
            ),
          ],
        ),
        if (summary.pendingSales.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(strings.text('dashboardNoPendingSales')),
          )
        else
          for (final sale in summary.pendingSales.take(5))
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text(
                  '${strings.text('dashboardLocalSale')} ${sale.id.substring(0, sale.id.length > 8 ? 8 : sale.id.length)}',
                ),
                subtitle: Text(_formatDateTime(context, sale.createdAt)),
                trailing: Text(
                  '${sale.amount.toStringAsFixed(2)} ${sale.currencyCode}',
                ),
              ),
            ),
      ],
    );
  }

  Widget _confirmedSection(
    BuildContext context,
    AppLocalizations strings,
    AuthSession session,
    DashboardController controller,
  ) {
    final theme = Theme.of(context);
    final snapshot = controller.visibleServerSnapshot;
    if (snapshot == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.text('dashboardServerStatsUnavailable')),
              if (controller.serverError != null) ...[
                const SizedBox(height: 6),
                Text(controller.serverError!, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: controller.load,
                icon: const Icon(Icons.refresh),
                label: Text(strings.text('retry')),
              ),
            ],
          ),
        ),
      );
    }

    final isCached = controller.isShowingCachedData;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          strings.text('dashboardConfirmedData'),
          subtitle: isCached
              ? strings
                    .text('dashboardCachedData')
                    .replaceFirst(
                      '{date}',
                      _formatDateTime(context, snapshot.generatedAt),
                    )
              : '${strings.text('dashboardConfirmedByServer')} · ${_formatDateTime(context, snapshot.generatedAt)}',
        ),
        if (isCached && controller.serverError != null)
          Card(
            color: theme.colorScheme.error.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(strings.text('dashboardShowingCachedData')),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _metric(
              context,
              icon: Icons.point_of_sale_outlined,
              label: strings.text('dashboardRevenueToday'),
              value: _formatAmount(snapshot.salesAmount, session),
            ),
            _metric(
              context,
              icon: Icons.receipt_long_outlined,
              label: strings.text('dashboardSalesCount'),
              value: '${snapshot.salesCount}',
            ),
            _metric(
              context,
              icon: Icons.inventory_2_outlined,
              label: strings.text('dashboardProductsSold'),
              value: snapshot.soldUnits.toStringAsFixed(0),
              caption: strings.text('dashboardUnits'),
            ),
            _metric(
              context,
              icon: Icons.payments_outlined,
              label: strings.text('dashboardPaymentsReceived'),
              value: _formatAmount(snapshot.paymentsReceived, session),
            ),
          ],
        ),
        _sectionTitle(context, strings.text('dashboardPaymentBreakdown')),
        if (snapshot.paymentsByMethod.isEmpty)
          Text(strings.text('dashboardNoPayments'))
        else
          for (final payment in snapshot.paymentsByMethod)
            Card(
              child: ListTile(
                title: Text(_paymentMethodLabel(strings, payment.method)),
                trailing: Text(_formatAmount(payment.amount, session)),
              ),
            ),
        _sectionTitle(context, strings.text('dashboardCashRegister')),
        Card(
          child: ListTile(
            leading: Icon(
              snapshot.cashRegisterStatus == 'open'
                  ? Icons.lock_open_outlined
                  : Icons.lock_outline,
              color: snapshot.cashRegisterStatus == 'open'
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            title: Text(
              strings.text(
                snapshot.cashRegisterStatus == 'open'
                    ? 'dashboardRegisterOpen'
                    : 'dashboardRegisterClosed',
              ),
            ),
            subtitle: snapshot.cashRegisterOpenedAt == null
                ? null
                : Text(
                    '${strings.text('dashboardRegisterOpenedAt')}: ${_formatDateTime(context, snapshot.cashRegisterOpenedAt!)}',
                  ),
          ),
        ),
        _sectionTitle(context, strings.text('dashboardAlerts')),
        if (snapshot.alerts.isEmpty)
          Card(
            child: ListTile(
              leading: Icon(
                Icons.check_circle_outline,
                color: theme.colorScheme.primary,
              ),
              title: Text(strings.text('dashboardNoAlerts')),
            ),
          )
        else
          for (final alert in snapshot.alerts)
            Card(
              color: theme.colorScheme.error.withValues(alpha: 0.07),
              child: ListTile(
                leading: Icon(
                  Icons.warning_amber_outlined,
                  color: theme.colorScheme.error,
                ),
                title: Text(_alertText(strings, alert)),
              ),
            ),
        _sectionTitle(context, strings.text('dashboardRecentOperations')),
        if (snapshot.recentOperations.isEmpty)
          Text(strings.text('dashboardNoRecentOperations'))
        else
          for (final operation in snapshot.recentOperations)
            Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_outlined),
                title: Text(operation.reference),
                subtitle: Text(
                  '${_formatDateTime(context, operation.occurredAt)} · ${strings.text('paymentStatus_${operation.paymentStatus}')}',
                ),
                trailing: Text(_formatAmount(operation.amount, session)),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final session = widget.authController.session!;
    final location = widget.authController.selectedWorkLocation;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('dashboardTitle')),
        actions: [
          IconButton(
            tooltip: 'Point de vente',
            onPressed: location == null ? null : _openPos,
            icon: const Icon(Icons.point_of_sale),
          ),
          IconButton(
            tooltip: strings.text('productCatalog'),
            onPressed: location == null ? null : _openProductCatalog,
            icon: const Icon(Icons.inventory_2_outlined),
          ),
          IconButton(
            tooltip: strings.text('changeWorkLocation'),
            onPressed: _openCompanyProfile,
            icon: const Icon(Icons.location_on_outlined),
          ),
          IconButton(
            tooltip: strings.text('account'),
            onPressed: _openAccount,
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: strings.text('diagnostics'),
            onPressed: widget.onOpenDiagnostics,
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: location == null
            ? _noLocation(context, strings)
            : AnimatedBuilder(
                animation: _dashboardController,
                builder: (context, _) => RefreshIndicator(
                  onRefresh: _dashboardController.load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      Text(
                        '${session.businessName} · ${location.name}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      _statusBanner(context, strings, _dashboardController),
                      _confirmedSection(
                        context,
                        strings,
                        session,
                        _dashboardController,
                      ),
                      _localSalesSection(
                        context,
                        strings,
                        session,
                        _dashboardController.localSummary,
                        _dashboardController.localError,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
