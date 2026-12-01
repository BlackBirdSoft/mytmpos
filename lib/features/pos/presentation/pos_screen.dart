import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../dashboard/data/pending_sales_repository.dart';
import '../../products/application/product_catalog_controller.dart';
import '../../products/data/product_catalog_repository.dart';
import '../../products/domain/product_catalog_models.dart';
import '../../products/presentation/product_barcode_scanner_screen.dart';
import '../data/pos_local_repository.dart';
import '../data/suspended_cart_repository.dart';
import '../domain/pos_models.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({
    required this.authController,
    required this.pendingSalesRepository,
    required this.productCatalogRepository,
    required this.posLocalRepository,
    required this.suspendedCartRepository,
    this.onOpenDashboard,
    super.key,
  });

  final AuthSessionController authController;
  final PendingSalesRepository pendingSalesRepository;
  final ProductCatalogRepository productCatalogRepository;
  final PosLocalRepository posLocalRepository;
  final SuspendedCartRepository suspendedCartRepository;
  final VoidCallback? onOpenDashboard;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> with WidgetsBindingObserver {
  late final ProductCatalogController _catalogController =
      ProductCatalogController(
        authController: widget.authController,
        repository: widget.productCatalogRepository,
      );
  final Connectivity _connectivity = Connectivity();
  final _searchController = TextEditingController();
  final _globalDiscountController = TextEditingController();
  final _shippingController = TextEditingController();
  final _notesController = TextEditingController();
  final _openingAmountController = TextEditingController(text: '0');
  final _random = Random.secure();
  Timer? _searchDebounce;
  Timer? _draftSaveDebounce;
  Future<void> _draftSaveQueue = Future<void>.value();
  late final StreamSubscription<List<ConnectivityResult>>
  _connectivitySubscription;

  PosConfiguration? _configuration;
  PosQuote? _quote;
  String? _configurationError;
  String? _quoteError;
  bool _isLoadingConfiguration = true;
  bool _isQuoting = false;
  bool _isSubmitting = false;
  bool _isSyncingPending = false;
  bool _isChangingRegister = false;
  bool _isChangingCart = false;
  bool _isLoadingSuspendedCarts = true;
  bool _showOnlyFavorites = false;
  int _selectedDestinationIndex = 0;
  String? _activeCartId;
  DateTime? _activeCartCreatedAt;
  String _discountType = 'fixed';
  int? _selectedCustomerId;
  int? _selectedTaxId;
  List<_CartLine> _cart = [];
  List<_AdditionalChargeLine> _additionalCharges = [];
  List<_PaymentLine> _payments = [];
  List<PendingSaleRecord> _pendingSales = [];
  List<SuspendedCartRecord> _suspendedCarts = [];
  PendingSaleRecord? _activePendingSale;

  AuthSession get _session => widget.authController.session!;
  int get _locationId => widget.authController.selectedWorkLocation!.id;
  List<PendingSaleRecord> get _currentPendingSales => _pendingSales
      .where(
        (sale) =>
            sale.userId == _session.userId &&
            sale.businessId == _session.businessId &&
            sale.locationId == _locationId,
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _catalogController.addListener(_catalogChanged);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
      onError: (Object error) {
        if (mounted) {
          _showMessage('État réseau indisponible : $error');
        }
      },
    );
    unawaited(_catalogController.initialize());
    unawaited(_loadConfiguration());
    unawaited(_loadSuspendedCarts());
    unawaited(_loadPendingSales(syncOnLoad: true));
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    if (results.any((result) => result != ConnectivityResult.none)) {
      unawaited(_catalogController.synchronize());
    }
    if (results.any((result) => result != ConnectivityResult.none) &&
        _currentPendingSales.isNotEmpty &&
        mounted) {
      unawaited(_syncPendingSales());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_catalogController.synchronize());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _draftSaveDebounce?.cancel();
      unawaited(_persistActiveDraft());
    }
  }

  void _catalogChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _draftSaveDebounce?.cancel();
    unawaited(_persistActiveDraft());
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_connectivitySubscription.cancel());
    _catalogController.removeListener(_catalogChanged);
    _catalogController.dispose();
    _searchController.dispose();
    _globalDiscountController.dispose();
    _shippingController.dispose();
    _notesController.dispose();
    _openingAmountController.dispose();
    for (final charge in _additionalCharges) {
      charge.dispose();
    }
    for (final line in _cart) {
      line.dispose();
    }
    for (final payment in _payments) {
      payment.dispose();
    }
    super.dispose();
  }

  Future<void> _loadConfiguration() async {
    final location = widget.authController.selectedWorkLocation;
    final session = widget.authController.session;
    if (location == null || session == null) {
      setState(() {
        _isLoadingConfiguration = false;
        _configurationError =
            'Une session et un emplacement autorisé sont nécessaires.';
      });
      return;
    }

    PosConfiguration? cached;
    try {
      cached = await widget.posLocalRepository.loadConfiguration(
        session: session,
        locationId: location.id,
      );
      final cachedConfiguration = cached;
      if (cachedConfiguration != null && mounted) {
        setState(() {
          _configuration = cachedConfiguration;
          _selectedCustomerId = cachedConfiguration.defaultCustomerId;
          _initializePaymentMethods(cachedConfiguration);
        });
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() => _configurationError = error.message);
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _configurationError = error.message);
      }
    }

    try {
      final response = await widget.authController.fetchPosOptions();
      final configuration = PosConfiguration.fromJson(response);
      if (mounted) {
        setState(() {
          _configuration = configuration;
          _configurationError = null;
          _selectedCustomerId = configuration.defaultCustomerId;
          _initializePaymentMethods(configuration);
        });
      }
      await widget.posLocalRepository.saveConfiguration(
        session: widget.authController.session!,
        locationId: _locationId,
        configuration: response,
      );
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() {
          _configuration = cached;
          _configurationError = cached == null
              ? '${error.message} Les options du point de vente doivent d’abord être chargées en ligne.'
              : null;
        });
      }
    } on AuthTransportException catch (error) {
      if (mounted) {
        setState(() {
          _configuration = cached;
          _configurationError = cached == null
              ? '${error.message} Les options du point de vente doivent d’abord être chargées en ligne.'
              : null;
        });
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() {
          _configuration ??= cached;
          _configurationError = error.message;
        });
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() {
          _configuration = cached;
          _configurationError = error.message;
        });
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _configuration = cached;
          _configurationError = error.message;
        });
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        setState(() {
          _configuration ??= cached;
          _configurationError = error.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingConfiguration = false);
      }
    }
  }

  Future<void> _runRegisterAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    var actionCompleted = false;
    setState(() => _isChangingRegister = true);
    try {
      await action();
      actionCompleted = true;
      await _refreshRegisterConfiguration();
      if (mounted) {
        _showMessage(successMessage);
      }
    } on AuthNetworkException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } on AuthTransportException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } on AuthApiException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } on AuthProtocolException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } on AuthSessionStorageException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } on FormatException catch (error) {
      _showRegisterActionError(error.message, actionCompleted);
    } finally {
      if (mounted) {
        setState(() => _isChangingRegister = false);
      }
    }
  }

  Future<void> _refreshRegisterConfiguration() async {
    final response = await widget.authController.fetchPosOptions();
    final configuration = PosConfiguration.fromJson(response);
    await widget.posLocalRepository.saveConfiguration(
      session: widget.authController.session!,
      locationId: _locationId,
      configuration: response,
    );
    if (mounted) {
      setState(() {
        _configuration = configuration;
        _configurationError = null;
        _selectedCustomerId = configuration.defaultCustomerId;
        _initializePaymentMethods(configuration);
      });
    }
  }

  void _showRegisterActionError(String message, bool actionCompleted) {
    _showMessage(
      actionCompleted
          ? 'La caisse a été modifiée, mais son actualisation a échoué : $message'
          : message,
    );
  }

  Future<void> _openCashRegister() async {
    final openingAmount = _openingAmountController.text.trim().isEmpty
        ? 0.0
        : double.tryParse(_openingAmountController.text.trim());
    if (openingAmount == null || !openingAmount.isFinite || openingAmount < 0) {
      _showMessage('Le fond de caisse initial est invalide.');
      return;
    }
    await _runRegisterAction(
      () async => widget.authController.openPosRegister(openingAmount),
      'Session de caisse ouverte.',
    );
  }

  Future<void> _closeCashRegister() async {
    if (_isSubmitting) {
      _showMessage('Attendez la fin de la validation de la vente.');
      return;
    }
    if (_isChangingCart) {
      return;
    }
    setState(() => _isChangingCart = true);
    try {
      if (!await _suspendActiveCart() || !mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _isChangingCart = false);
      }
    }
    if (_currentPendingSales.isNotEmpty) {
      _showMessage(
        'Synchronisez les ventes en attente avant de fermer la caisse.',
      );
      return;
    }
    final amountController = TextEditingController();
    final cardSlipsController = TextEditingController(text: '0');
    final chequesController = TextEditingController(text: '0');
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clôturer la session de caisse'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Montant compté en caisse',
                ),
              ),
              TextField(
                controller: cardSlipsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nombre de reçus carte',
                ),
              ),
              TextField(
                controller: chequesController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nombre de chèques',
                ),
              ),
              TextField(
                controller: noteController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note de clôture (facultative)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clôturer'),
          ),
        ],
      ),
    );
    final closingAmount = double.tryParse(amountController.text.trim());
    final cardSlips = int.tryParse(cardSlipsController.text.trim());
    final cheques = int.tryParse(chequesController.text.trim());
    final closingNote = noteController.text.trim();
    amountController.dispose();
    cardSlipsController.dispose();
    chequesController.dispose();
    noteController.dispose();
    if (confirmed != true || !mounted) {
      return;
    }
    if (closingAmount == null ||
        !closingAmount.isFinite ||
        closingAmount < 0 ||
        cardSlips == null ||
        cardSlips < 0 ||
        cheques == null ||
        cheques < 0) {
      _showMessage('Les montants ou décomptes de clôture sont invalides.');
      return;
    }
    await _runRegisterAction(
      () async => widget.authController.closePosRegister(
        closingAmount: closingAmount,
        totalCardSlips: cardSlips,
        totalCheques: cheques,
        closingNote: closingNote,
      ),
      'Session de caisse clôturée.',
    );
  }

  void _initializePaymentMethods(PosConfiguration configuration) {
    if (_payments.isNotEmpty || configuration.paymentMethods.isEmpty) {
      return;
    }
    _payments.add(
      _PaymentLine(method: configuration.paymentMethods.first.code),
    );
  }

  Future<void> _loadPendingSales({bool syncOnLoad = false}) async {
    try {
      final records = await widget.pendingSalesRepository.loadPendingSales();
      if (mounted) {
        setState(() => _pendingSales = records);
      }
      if (mounted && syncOnLoad && _currentPendingSales.isNotEmpty) {
        final connectivity = await _connectivity.checkConnectivity();
        if (mounted &&
            connectivity.any((result) => result != ConnectivityResult.none)) {
          unawaited(_syncPendingSales());
        }
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    }
  }

  Future<void> _loadSuspendedCarts() async {
    try {
      final session = widget.authController.session;
      final location = widget.authController.selectedWorkLocation;
      if (session == null || location == null) {
        return;
      }
      final records = await widget.suspendedCartRepository.loadForScope(
        session,
        location.id,
      );
      if (mounted) {
        setState(() => _suspendedCarts = records);
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingSuspendedCarts = false);
      }
    }
  }

  Map<String, Object?> _suspendedCartPayload() => {
    'items': _cart
        .map(
          (line) => {
            'product': line.product.toJson(),
            'variation_id': line.variation.id,
            'lot': line.lot?.toJson(),
            'quantity': line.quantity,
            'serial_numbers': line.serialNumbersText
                .split(RegExp(r'[\r\n,;]+'))
                .map((serial) => serial.trim())
                .where((serial) => serial.isNotEmpty)
                .toList(growable: false),
            'price_override': line.priceOverride,
            'discount_type': line.discountType,
            'discount_amount': line.discountAmount,
          },
        )
        .toList(growable: false),
    'sale': _salePayload(),
    'payment_auto_amounts': _payments
        .map((payment) => payment.autoAmount)
        .toList(growable: false),
    if (_activePendingSale != null) 'pending_sale_id': _activePendingSale!.id,
  };

  SuspendedCartRecord? _makeSuspendedCartRecord() {
    final id = _activeCartId;
    final session = widget.authController.session;
    final location = widget.authController.selectedWorkLocation;
    if (id == null || session == null || location == null) {
      return null;
    }
    final now = DateTime.now();
    return SuspendedCartRecord(
      id: id,
      userId: session.userId,
      businessId: session.businessId,
      locationId: location.id,
      createdAt: _activeCartCreatedAt ?? now,
      updatedAt: now,
      productUnits: _cart.fold<double>(
        0,
        (total, line) => total + line.quantity,
      ),
      estimatedTotal: _localEstimate,
      payload: _suspendedCartPayload(),
    );
  }

  Future<SuspendedCartRecord?> _persistActiveDraft() async {
    final record = _makeSuspendedCartRecord();
    if (record == null) {
      return null;
    }
    final write = _draftSaveQueue
        .catchError((Object _) {})
        .then((_) => widget.suspendedCartRepository.save(record));
    _draftSaveQueue = write;
    try {
      await write;
      return record;
    } on AuthSessionStorageException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
    return null;
  }

  Future<void> _deleteActiveDraft() async {
    final id = _activeCartId;
    if (id == null) {
      return;
    }
    _draftSaveDebounce?.cancel();
    try {
      await _draftSaveQueue.catchError((Object _) {});
      await widget.suspendedCartRepository.delete(id);
      _suspendedCarts.removeWhere((cart) => cart.id == id);
    } on AuthSessionStorageException catch (error) {
      _showMessage(
        'La vente a été enregistrée, mais le panier local n’a pas pu être supprimé : ${error.message}',
      );
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
  }

  void _queueActiveDraftSave() {
    if (_activeCartId == null) {
      return;
    }
    _draftSaveDebounce?.cancel();
    _draftSaveDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(_persistActiveDraft());
    });
  }

  Future<bool> _suspendActiveCart() async {
    if (_isSubmitting) {
      _showMessage('Attendez la fin de la validation de la vente.');
      return false;
    }
    final activeId = _activeCartId;
    if (activeId == null) {
      return true;
    }
    _draftSaveDebounce?.cancel();
    final record = await _persistActiveDraft();
    if (record == null || !mounted) {
      return false;
    }
    setState(() {
      _suspendedCarts = [
        record,
        ..._suspendedCarts.where((cart) => cart.id != record.id),
      ];
      _clearCart();
      _selectedDestinationIndex = 0;
    });
    return true;
  }

  Future<void> _createSuspendedCart() async {
    if (_isChangingCart) {
      return;
    }
    if (_configuration?.registerOpen != true) {
      _showMessage('Ouvrez une session de caisse avant de créer un panier.');
      return;
    }
    setState(() => _isChangingCart = true);
    try {
      if (!await _suspendActiveCart() || !mounted) {
        return;
      }
      final now = DateTime.now();
      setState(() {
        _activeCartId = _newRequestUuid();
        _activeCartCreatedAt = now;
        _activePendingSale = null;
        _selectedDestinationIndex = 1;
      });
      _resetProductSearch();
      final saved = await _persistActiveDraft();
      if (saved == null && mounted) {
        setState(_clearCart);
      }
    } finally {
      if (mounted) {
        setState(() => _isChangingCart = false);
      }
    }
  }

  Future<void> _deleteSuspendedCart(SuspendedCartRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce panier ?'),
        content: const Text('Cette action est irréversible.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      await widget.suspendedCartRepository.delete(record.id);
      if (mounted) {
        setState(
          () => _suspendedCarts.removeWhere((cart) => cart.id == record.id),
        );
      }
    } on AuthSessionStorageException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _openSuspendedCart(SuspendedCartRecord record) async {
    if (_isChangingCart) {
      return;
    }
    if (_configuration?.registerOpen != true) {
      _showMessage('Ouvrez une session de caisse pour continuer une vente.');
      return;
    }
    setState(() => _isChangingCart = true);
    try {
      if (!await _suspendActiveCart() || !mounted) {
        return;
      }
      final session = _session;
      final locationId = _locationId;
      final records = await widget.pendingSalesRepository.loadPendingSales();
      final pendingId = record.payload['pending_sale_id'];
      final pendingSale = pendingId is String
          ? records
                .where(
                  (sale) =>
                      sale.id == pendingId &&
                      sale.userId == session.userId &&
                      sale.businessId == session.businessId &&
                      sale.locationId == locationId,
                )
                .firstOrNull
          : null;
      if (pendingSale?.payload['submission_may_have_completed'] == true) {
        _showMessage(
          'Cette vente peut déjà avoir été reçue. Synchronisez-la avant de la modifier.',
        );
        return;
      }

      final rawItems = record.payload['items'];
      final rawSale = record.payload['sale'];
      if (rawItems is! List || rawSale is! Map) {
        throw const FormatException('Le contenu du panier est invalide.');
      }
      final sale = Map<String, dynamic>.from(rawSale);
      final lines = <_CartLine>[];
      for (final rawItem in rawItems) {
        if (rawItem is! Map) {
          throw const FormatException('Une ligne du panier est invalide.');
        }
        final item = Map<String, dynamic>.from(rawItem);
        final rawProduct = item['product'];
        final variationId = item['variation_id'];
        final quantity = item['quantity'];
        final rawLot = item['lot'];
        final serials = item['serial_numbers'];
        final priceOverride = item['price_override'];
        final discountType = item['discount_type'];
        final discountAmount = item['discount_amount'];
        if (rawProduct is! Map ||
            variationId is! int ||
            quantity is! num ||
            !quantity.isFinite ||
            quantity <= 0 ||
            (rawLot != null && rawLot is! Map) ||
            serials is! List ||
            !serials.every((serial) => serial is String) ||
            (priceOverride != null &&
                (priceOverride is! num || !priceOverride.isFinite)) ||
            (discountType != 'fixed' && discountType != 'percentage') ||
            discountAmount is! num ||
            !discountAmount.isFinite ||
            discountAmount < 0) {
          throw const FormatException('Une ligne du panier est invalide.');
        }
        final product = CatalogProduct.fromJson(
          Map<String, dynamic>.from(rawProduct),
        );
        final variation = product.variations
            .where((candidate) => candidate.id == variationId)
            .firstOrNull;
        if (variation == null) {
          throw const FormatException(
            'Une variante du panier est introuvable.',
          );
        }
        final lot = rawLot == null
            ? null
            : CatalogLot.fromJson(Map<String, dynamic>.from(rawLot));
        if (lot != null &&
            !variation.lots.any((candidate) => candidate.id == lot.id)) {
          throw const FormatException('Un lot du panier est introuvable.');
        }
        lines.add(
          _CartLine(
            product: product,
            variation: variation,
            lot: lot,
            quantity: quantity.toDouble(),
            serialNumbersText: serials.cast<String>().join('\n'),
            priceOverride: (priceOverride as num?)?.toDouble(),
            discountType: discountType as String,
            discountAmount: discountAmount.toDouble(),
          ),
        );
      }

      final paymentItems = sale['payments'];
      if (paymentItems is! List) {
        throw const FormatException('Les paiements du panier sont invalides.');
      }
      final autoAmounts = record.payload['payment_auto_amounts'];
      final payments = <_PaymentLine>[];
      for (var index = 0; index < paymentItems.length; index++) {
        final item = paymentItems[index];
        if (item is! Map) {
          throw const FormatException('Un paiement du panier est invalide.');
        }
        final payment = Map<String, dynamic>.from(item);
        final method = payment['method'];
        final amount = payment['amount'];
        if (method is! String ||
            amount is! num ||
            !amount.isFinite ||
            amount < 0) {
          throw const FormatException('Un paiement du panier est invalide.');
        }
        payments.add(
          _PaymentLine(method: method, amount: amount.toDouble())
            ..autoAmount =
                autoAmounts is List &&
                index < autoAmounts.length &&
                autoAmounts[index] == true,
        );
      }

      final extras = sale['additional_charges'];
      if (extras is! List) {
        throw const FormatException('Les frais du panier sont invalides.');
      }
      final additionalCharges = <_AdditionalChargeLine>[];
      for (final item in extras) {
        if (item is! Map) {
          throw const FormatException('Un frais du panier est invalide.');
        }
        final extra = Map<String, dynamic>.from(item);
        final label = extra['label'];
        final amount = extra['amount'];
        if (label is! String ||
            amount is! num ||
            !amount.isFinite ||
            amount < 0) {
          throw const FormatException('Un frais du panier est invalide.');
        }
        additionalCharges.add(
          _AdditionalChargeLine(label: label, amount: amount.toDouble()),
        );
      }

      final customerId = sale['customer_id'];
      final discountType = sale['discount_type'];
      final discountAmount = sale['discount_amount'];
      final taxId = sale['tax_rate_id'];
      final shipping = sale['shipping_charges'];
      final notes = sale['notes'];
      if ((customerId != null && customerId is! int) ||
          (discountType != 'fixed' && discountType != 'percentage') ||
          discountAmount is! num ||
          !discountAmount.isFinite ||
          discountAmount < 0 ||
          (taxId != null && taxId is! int) ||
          shipping is! num ||
          !shipping.isFinite ||
          shipping < 0 ||
          notes is! String) {
        throw const FormatException('Les paramètres du panier sont invalides.');
      }
      final previousCart = _cart;
      final previousPayments = _payments;
      final previousCharges = _additionalCharges;
      setState(() {
        _cart = lines;
        _payments = payments;
        _additionalCharges = additionalCharges;
        _selectedCustomerId = customerId as int?;
        _discountType = discountType as String;
        _globalDiscountController.text = '$discountAmount';
        _selectedTaxId = taxId as int?;
        _shippingController.text = '$shipping';
        _notesController.text = notes;
        _activeCartId = record.id;
        _activeCartCreatedAt = record.createdAt;
        _activePendingSale = pendingSale;
        _suspendedCarts.removeWhere((cart) => cart.id == record.id);
        _selectedDestinationIndex = 2;
      });
      _disposeCartControllersAfterFrame(
        previousCart,
        previousPayments,
        previousCharges,
      );
      _resetProductSearch();
      _changedCart();
    } on FormatException catch (error) {
      _showMessage(error.message);
    } on AuthSessionStorageException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() => _isChangingCart = false);
      }
    }
  }

  void _searchLater({String? mode}) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) {
        return;
      }
      unawaited(
        _catalogController.search(
          value: _searchController.text,
          mode: mode ?? 'any',
          categoryId: null,
          brandId: null,
        ),
      );
    });
  }

  void _resetProductSearch() {
    _searchController.clear();
    unawaited(
      _catalogController.search(
        value: '',
        mode: 'any',
        categoryId: null,
        brandId: null,
      ),
    );
  }

  Future<void> _openScanner() async {
    if (_isChangingCart) {
      return;
    }
    if (_activeCartId == null) {
      await _createSuspendedCart();
      if (!mounted || _activeCartId == null) {
        return;
      }
    }
    final product = await Navigator.of(context).push<CatalogProduct>(
      MaterialPageRoute<CatalogProduct>(
        builder: (_) => ProductBarcodeScannerScreen(onLookup: _lookupBarcode),
      ),
    );
    if (product != null && mounted) {
      await _chooseProduct(product);
    }
  }

  Future<ProductBarcodeLookupResult> _lookupBarcode(String code) async {
    await _catalogController.search(
      value: code,
      mode: 'barcode',
      categoryId: null,
      brandId: null,
    );
    for (final product in _catalogController.products) {
      if (product.matchesBarcode(code)) {
        return ProductBarcodeLookupResult.found(product);
      }
    }
    final error = _catalogController.error;
    return error == null
        ? const ProductBarcodeLookupResult.notFound()
        : ProductBarcodeLookupResult.failed(error);
  }

  Future<void> _chooseProduct(CatalogProduct product) async {
    if (_isChangingCart) {
      return;
    }
    if (_activeCartId == null) {
      _showMessage('Créez ou ouvrez un panier avant d’ajouter un produit.');
      return;
    }
    if (!product.isSaleable) {
      _showMessage('Ce produit ne peut pas être vendu.');
      return;
    }
    if (product.variations.isEmpty) {
      _showMessage('Aucune variante vendable n’est disponible.');
      return;
    }

    final quantityController = TextEditingController(text: '1');
    var selectedVariation = product.variations.first;
    var selectedLotId = null as int?;
    var quantity = 1.0;
    final allowsDecimal =
        !product.requiresSerialNumber &&
        product.units.any((unit) => unit.allowDecimal);
    final selection = await showModalBottomSheet<_ProductSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final selectedLot = selectedVariation.lots
              .where((lot) => lot.id == selectedLotId)
              .firstOrNull;
          final availableQuantity =
              selectedLot?.availableQuantity ?? selectedVariation.stock;
          final quantityIsValid =
              quantity > 0 &&
              quantity.isFinite &&
              (allowsDecimal || quantity == quantity.roundToDouble()) &&
              (availableQuantity == null ||
                  quantity <= availableQuantity + 0.000001);
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.82,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  MediaQuery.viewInsetsOf(context).bottom + 16,
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        product.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: [
                          if (product.description?.isNotEmpty == true)
                            Text(product.description!),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (product.sku?.isNotEmpty == true)
                                Chip(label: Text('SKU ${product.sku}')),
                              if (product.brand != null)
                                Chip(label: Text(product.brand!.name)),
                              if (product.category != null)
                                Chip(label: Text(product.category!.name)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<int>(
                            initialValue: selectedVariation.id,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Variante',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final variation in product.variations)
                                DropdownMenuItem(
                                  value: variation.id,
                                  child: Text(_variationLabel(variation)),
                                ),
                            ],
                            onChanged: (variationId) {
                              final variation = product.variations
                                  .where((item) => item.id == variationId)
                                  .firstOrNull;
                              if (variation != null) {
                                setModalState(() {
                                  selectedVariation = variation;
                                  selectedLotId = null;
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Prix : ${_formatAmount(selectedVariation.price)}'
                            '${availableQuantity == null ? '' : ' · Disponible : ${_formatQuantity(availableQuantity)}'}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (selectedVariation.components.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Composition : ${selectedVariation.components.map((component) => '${component.productName} × ${_formatQuantity(component.quantity)}').join(', ')}',
                            ),
                          ],
                          if (selectedVariation.lots.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<int?>(
                              initialValue: selectedLotId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Lot',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('Affectation automatique (FIFO)'),
                                ),
                                for (final lot in selectedVariation.lots)
                                  DropdownMenuItem<int?>(
                                    value: lot.id,
                                    child: Text(
                                      '${lot.lotNumber ?? 'Lot #${lot.id}'} · Disponible ${_formatQuantity(lot.availableQuantity)}'
                                      '${lot.expiresAt == null ? '' : ' · Expire ${lot.expiresAt}'}',
                                    ),
                                  ),
                              ],
                              onChanged: (lotId) =>
                                  setModalState(() => selectedLotId = lotId),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Expanded(child: Text('Quantité')),
                              IconButton(
                                tooltip: 'Diminuer',
                                onPressed: quantity <= 1
                                    ? null
                                    : () => setModalState(() {
                                        quantity = max(
                                          allowsDecimal ? 0.1 : 1,
                                          quantity - (allowsDecimal ? 0.1 : 1),
                                        );
                                        quantityController.text =
                                            _formatQuantity(quantity);
                                      }),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              SizedBox(
                                width: 84,
                                child: TextField(
                                  controller: quantityController,
                                  textAlign: TextAlign.center,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: allowsDecimal,
                                  ),
                                  onChanged: (value) => setModalState(
                                    () => quantity =
                                        double.tryParse(
                                          value.replaceAll(',', '.'),
                                        ) ??
                                        0,
                                  ),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Augmenter',
                                onPressed: () => setModalState(() {
                                  quantity += allowsDecimal ? 0.1 : 1;
                                  quantityController.text = _formatQuantity(
                                    quantity,
                                  );
                                }),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                          if (!quantityIsValid)
                            Text(
                              'Vérifiez la quantité et le stock disponible.',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Annuler'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: quantityIsValid
                                ? () => Navigator.of(context).pop(
                                    _ProductSelection(
                                      variation: selectedVariation,
                                      quantity: quantity,
                                      lot: selectedLot,
                                    ),
                                  )
                                : null,
                            icon: const Icon(Icons.add_shopping_cart),
                            label: const Text('Ajouter au panier'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    quantityController.dispose();
    if (selection == null || !mounted) {
      return;
    }

    final existingIndex = _cart.indexWhere(
      (line) =>
          line.variation.id == selection.variation.id &&
          line.lot?.id == selection.lot?.id,
    );
    setState(() {
      if (existingIndex < 0) {
        _cart.add(
          _CartLine(
            product: product,
            variation: selection.variation,
            lot: selection.lot,
            quantity: selection.quantity,
          ),
        );
      } else {
        _cart[existingIndex].quantity += selection.quantity;
      }
    });
    _changedCart();
    _showMessage('${product.name} ajouté au panier.');
  }

  void _changedCart() {
    _quote = null;
    _quoteError = null;
    _queueActiveDraftSave();
    if (_cart.isEmpty || _configuration == null) {
      setState(() {});
      return;
    }
    _syncAutomaticPayment(_quote?.total ?? _localEstimate);
    setState(() {});
  }

  Future<void> _refreshQuote() async {
    if (_cart.isEmpty || _configuration == null) {
      return;
    }
    setState(() {
      _isQuoting = true;
      _quoteError = null;
    });
    try {
      final response = await widget.authController.quotePosSale(_salePayload());
      final quote = PosQuote.fromJson(response);
      if (mounted) {
        setState(() {
          _quote = quote;
          _quoteError = null;
        });
        _syncAutomaticPayment(quote.total);
      }
    } on AuthNetworkException catch (error) {
      if (mounted) {
        setState(() => _quoteError = error.message);
      }
    } on AuthTransportException catch (error) {
      if (mounted) {
        setState(() => _quoteError = error.message);
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _quoteError = error.message);
      }
    } on AuthProtocolException catch (error) {
      if (mounted) {
        setState(() => _quoteError = error.message);
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _quoteError = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isQuoting = false);
      }
    }
  }

  void _syncAutomaticPayment(double total) {
    if (_payments.isEmpty) {
      return;
    }
    final first = _payments.first;
    if (first.autoAmount) {
      first.controller.text = total.toStringAsFixed(2);
    }
  }

  Map<String, Object?> _salePayload() {
    final additionalCharges = _additionalCharges
        .map((charge) {
          final amount = double.tryParse(charge.amountController.text.trim());
          if (amount == null || amount <= 0) {
            return null;
          }
          return {
            'label': charge.labelController.text.trim().isEmpty
                ? 'Frais supplémentaires'
                : charge.labelController.text.trim(),
            'amount': amount,
          };
        })
        .whereType<Map<String, Object?>>()
        .toList(growable: false);
    final payments = _payments
        .map(
          (payment) => {
            'method': payment.method,
            'amount': double.tryParse(payment.controller.text.trim()) ?? 0,
          },
        )
        .where((payment) => (payment['amount'] as double) > 0)
        .toList(growable: false);

    return {
      if (_selectedCustomerId != null) 'customer_id': _selectedCustomerId,
      'items': _cart
          .map(
            (line) => {
              'variation_id': line.variation.id,
              'quantity': line.quantity,
              if (line.lot != null) 'lot_no_line_id': line.lot!.id,
              if (line.product.requiresSerialNumber)
                'serial_numbers': line.serialNumbersText
                    .split(RegExp(r'[\r\n,;]+'))
                    .map((serial) => serial.trim())
                    .where((serial) => serial.isNotEmpty)
                    .toList(growable: false),
              if (line.priceOverride != null)
                'unit_price_override': line.priceOverride,
              if (line.discountAmount > 0) ...{
                'line_discount_type': line.discountType,
                'line_discount_amount': line.discountAmount,
              },
            },
          )
          .toList(growable: false),
      'discount_type': _discountType,
      'discount_amount':
          double.tryParse(_globalDiscountController.text.trim()) ?? 0,
      if (_selectedTaxId != null) 'tax_rate_id': _selectedTaxId,
      'shipping_charges': double.tryParse(_shippingController.text.trim()) ?? 0,
      'additional_charges': additionalCharges,
      'notes': _notesController.text.trim(),
      'payments': payments,
    };
  }

  double get _localEstimate {
    var subtotal = 0.0;
    for (final line in _cart) {
      var price = line.priceOverride ?? line.variation.price;
      if (line.discountType == 'percentage') {
        price *= 1 - line.discountAmount / 100;
      } else {
        price = max(0, price - line.discountAmount);
      }
      subtotal += price * line.quantity;
    }
    final discountAmount =
        double.tryParse(_globalDiscountController.text.trim()) ?? 0;
    if (_discountType == 'percentage') {
      subtotal *= 1 - min(discountAmount, 100) / 100;
    } else {
      subtotal = max(0, subtotal - discountAmount);
    }
    return subtotal +
        (double.tryParse(_shippingController.text.trim()) ?? 0) +
        _additionalCharges.fold<double>(
          0,
          (total, charge) =>
              total +
              (double.tryParse(charge.amountController.text.trim()) ?? 0),
        );
  }

  Future<void> _submitSale() async {
    final configuration = _configuration;
    if (configuration == null || _cart.isEmpty || _isSubmitting) {
      return;
    }
    if (!configuration.subscriptionActive && !widget.authController.isOffline) {
      _showMessage('L’abonnement ne permet pas de finaliser une vente.');
      return;
    }
    if (!configuration.registerOpen && !widget.authController.isOffline) {
      _showMessage(
        configuration.requiresSingleRegister
            ? 'Plusieurs sessions de caisse sont ouvertes. Fermez les sessions en trop.'
            : 'Ouvrez une session de caisse pour cet emplacement avant de vendre.',
      );
      return;
    }

    final requestUuid = _activePendingSale?.id ?? _newRequestUuid();
    final payload = _salePayload()..['request_uuid'] = requestUuid;
    PosQuote? authoritativeQuote;
    var saleSubmissionStarted = false;
    setState(() => _isSubmitting = true);
    try {
      if (widget.authController.isOffline) {
        await _keepSalePending(
          requestUuid,
          payload,
          _localEstimate,
          'En attente du retour de la connexion.',
        );
        return;
      }
      final quoteData = await widget.authController.quotePosSale(
        Map<String, Object?>.from(payload)..remove('request_uuid'),
      );
      authoritativeQuote = PosQuote.fromJson(quoteData);
      final displayedTotal = _quote?.total ?? _localEstimate;
      final pendingTotalChanged =
          _activePendingSale != null &&
          (authoritativeQuote.total - _activePendingSale!.amount).abs() > 0.01;
      if (pendingTotalChanged ||
          (authoritativeQuote.total - displayedTotal).abs() > 0.01) {
        final accepted = await _confirmServerTotal(authoritativeQuote);
        if (!accepted || !mounted) {
          return;
        }
      }

      final sale = Map<String, Object?>.from(payload)
        ..['expected_total'] = authoritativeQuote.total;
      final pending = _makePendingRecord(
        requestUuid,
        sale,
        authoritativeQuote.total,
        submissionMayHaveCompleted: true,
        syncError: 'Validation TicketMarchand en cours.',
      );
      await _savePendingRecord(pending);
      saleSubmissionStarted = true;
      final receiptData = await widget.authController.createPosSale(sale);
      final receipt = PosReceipt.fromJson(receiptData);
      await widget.pendingSalesRepository.markSynchronized(requestUuid);
      await _deleteActiveDraft();
      if (!mounted) {
        return;
      }
      setState(() {
        _pendingSales.removeWhere((record) => record.id == requestUuid);
        _clearCart();
      });
      await _showReceipt(receipt);
    } on AuthNetworkException catch (error) {
      await _keepSalePending(
        requestUuid,
        payload,
        authoritativeQuote?.total ?? _localEstimate,
        error.message,
      );
    } on AuthTransportException catch (error) {
      await _keepSalePending(
        requestUuid,
        payload,
        authoritativeQuote?.total ?? _localEstimate,
        error.message,
      );
    } on AuthApiException catch (error) {
      await _retainRejectedAttempt(
        error,
        submissionStarted: saleSubmissionStarted,
      );
      if (error.code == 'quote_changed') {
        _showMessage(
          'Le prix ou les conditions ont changé. Vérifiez le nouveau devis avant de confirmer.',
        );
        await _refreshQuote();
      } else {
        _showMessage(error.message);
      }
    } on AuthProtocolException catch (error) {
      if (saleSubmissionStarted) {
        await _clearAmbiguousCart();
      }
      _showMessage(error.message);
    } on AuthSessionStorageException catch (error) {
      if (saleSubmissionStarted) {
        await _clearAmbiguousCart();
      }
      _showMessage(error.message);
    } on FormatException catch (error) {
      if (saleSubmissionStarted) {
        await _clearAmbiguousCart();
      }
      _showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<bool> _confirmServerTotal(PosQuote quote) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer le total TicketMarchand'),
        content: Text(
          'Le serveur a recalculé les prix, taxes et remises. '
          'Le nouveau total est ${_formatAmount(quote.total)}. '
          'Voulez-vous confirmer la vente à ce montant ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Revoir le panier'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirmer la vente'),
          ),
        ],
      ),
    );
    return accepted ?? false;
  }

  Future<void> _keepSalePending(
    String requestUuid,
    Map<String, Object?> payload,
    double amount,
    String reason, {
    bool? submissionMayHaveCompleted,
  }) async {
    final record = _makePendingRecord(
      requestUuid,
      payload,
      amount,
      submissionMayHaveCompleted:
          submissionMayHaveCompleted ??
          _activePendingSale?.payload['submission_may_have_completed'] == true,
      syncError: reason,
    );

    try {
      await _savePendingRecord(record);
      if (!mounted) {
        return;
      }
      await _deleteActiveDraft();
      setState(() {
        _activePendingSale = record;
        _quote = null;
        _quoteError = reason;
        _clearCart();
      });
      _showMessage(
        'Vente conservée sur cet appareil. Elle sera validée par TicketMarchand lors de la synchronisation.',
      );
    } on AuthSessionStorageException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    } on StateError catch (error) {
      _showMessage(error.message);
    }
  }

  PendingSaleRecord _makePendingRecord(
    String requestUuid,
    Map<String, Object?> payload,
    double amount, {
    required bool submissionMayHaveCompleted,
    required String syncError,
  }) {
    final current = _session;
    final existing = _activePendingSale;
    return PendingSaleRecord(
      id: requestUuid,
      userId: current.userId,
      businessId: current.businessId,
      locationId: _locationId,
      createdAt: existing?.createdAt ?? DateTime.now(),
      amount: amount,
      productUnits: _cart.fold<double>(
        0,
        (total, line) => total + line.quantity,
      ),
      currencyCode: _configuration?.currencyCode.isNotEmpty == true
          ? _configuration!.currencyCode
          : current.businessCurrencyCode ?? '',
      payload: Map<String, Object?>.from(payload)
        ..['expected_total'] = amount
        ..['submission_may_have_completed'] = submissionMayHaveCompleted,
      syncError: syncError,
    );
  }

  Future<void> _savePendingRecord(PendingSaleRecord record) async {
    if (_activePendingSale == null) {
      await widget.pendingSalesRepository.enqueue(record);
    } else {
      await widget.pendingSalesRepository.update(record);
    }
    if (mounted) {
      setState(() => _activePendingSale = record);
    }
    await _loadPendingSales();
  }

  Future<void> _retainRejectedAttempt(
    AuthApiException error, {
    required bool submissionStarted,
  }) async {
    if (!submissionStarted) {
      return;
    }
    final pending = _activePendingSale;
    if (pending == null) {
      return;
    }
    final mayHaveCompleted =
        error.statusCode >= 500 ||
        error.code == 'idempotency_conflict' ||
        error.code == 'sale_in_progress';
    final record = _copyPendingRecord(
      pending,
      syncError: error.message,
      submissionMayHaveCompleted: mayHaveCompleted,
    );
    try {
      await _savePendingRecord(record);
    } on AuthSessionStorageException catch (storageError) {
      if (mayHaveCompleted) {
        await _clearAmbiguousCart();
      }
      _showMessage(storageError.message);
      return;
    } on FormatException catch (storageError) {
      if (mayHaveCompleted) {
        await _clearAmbiguousCart();
      }
      _showMessage(storageError.message);
      return;
    } on StateError catch (storageError) {
      if (mayHaveCompleted) {
        await _clearAmbiguousCart();
      }
      _showMessage(storageError.message);
      return;
    }
    if (mayHaveCompleted) {
      await _clearAmbiguousCart();
    }
  }

  Future<void> _clearAmbiguousCart() async {
    await _deleteActiveDraft();
    if (mounted) {
      setState(_clearCart);
    }
  }

  Future<void> _syncPendingSales() async {
    if (!mounted || _isSyncingPending || _isSubmitting) {
      return;
    }
    setState(() => _isSyncingPending = true);
    var synchronized = 0;
    try {
      final records = await widget.pendingSalesRepository.loadPendingSales();
      for (final record in records) {
        if (record.userId != _session.userId ||
            record.businessId != _session.businessId ||
            record.locationId != _locationId) {
          continue;
        }
        var submissionAttempted = false;
        try {
          final quoteData = await widget.authController.quotePosSale(
            Map<String, Object?>.from(record.payload)
              ..remove('request_uuid')
              ..remove('expected_total')
              ..remove('submission_may_have_completed'),
          );
          final quote = PosQuote.fromJson(quoteData);
          final mayHaveCompleted =
              record.payload['submission_may_have_completed'] == true;
          if ((quote.total - record.amount).abs() > 0.01 && !mayHaveCompleted) {
            await widget.pendingSalesRepository.update(
              _copyPendingRecord(
                record,
                syncError:
                    'Le total serveur (${_formatAmount(quote.total)}) diffère du montant enregistré. Chargez la vente et confirmez le nouveau devis.',
              ),
            );
            continue;
          }
          final sale = Map<String, Object?>.from(record.payload)
            ..['request_uuid'] = record.id
            ..remove('submission_may_have_completed')
            ..['expected_total'] = mayHaveCompleted
                ? record.amount
                : quote.total;
          final attempted = _copyPendingRecord(
            record,
            syncError: 'Synchronisation avec TicketMarchand en cours.',
            submissionMayHaveCompleted: true,
          );
          await widget.pendingSalesRepository.update(attempted);
          submissionAttempted = true;
          await widget.authController.createPosSale(sale);
          await widget.pendingSalesRepository.markSynchronized(record.id);
          synchronized++;
        } on AuthNetworkException catch (error) {
          await widget.pendingSalesRepository.update(
            _copyPendingRecord(
              record,
              syncError: error.message,
              submissionMayHaveCompleted:
                  submissionAttempted ||
                  record.payload['submission_may_have_completed'] == true,
            ),
          );
          break;
        } on AuthTransportException catch (error) {
          await widget.pendingSalesRepository.update(
            _copyPendingRecord(
              record,
              syncError: error.message,
              submissionMayHaveCompleted:
                  submissionAttempted ||
                  record.payload['submission_may_have_completed'] == true,
            ),
          );
          break;
        } on AuthApiException catch (error) {
          await widget.pendingSalesRepository.update(
            _copyPendingRecord(
              record,
              syncError: error.message,
              submissionMayHaveCompleted: submissionAttempted
                  ? error.statusCode >= 500 ||
                        error.code == 'idempotency_conflict' ||
                        error.code == 'sale_in_progress'
                  : record.payload['submission_may_have_completed'] == true,
            ),
          );
        } on AuthProtocolException catch (error) {
          await widget.pendingSalesRepository.update(
            _copyPendingRecord(
              record,
              syncError: error.message,
              submissionMayHaveCompleted:
                  submissionAttempted ||
                  record.payload['submission_may_have_completed'] == true,
            ),
          );
        } on FormatException catch (error) {
          await widget.pendingSalesRepository.update(
            _copyPendingRecord(
              record,
              syncError: error.message,
              submissionMayHaveCompleted:
                  submissionAttempted ||
                  record.payload['submission_may_have_completed'] == true,
            ),
          );
        }
      }
      await _loadPendingSales();
      if (synchronized > 0 && mounted) {
        _showMessage('$synchronized vente(s) synchronisée(s).');
      }
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncingPending = false);
      }
    }
  }

  PendingSaleRecord _copyPendingRecord(
    PendingSaleRecord record, {
    required String syncError,
    bool? submissionMayHaveCompleted,
  }) => PendingSaleRecord(
    id: record.id,
    userId: record.userId,
    businessId: record.businessId,
    locationId: record.locationId,
    createdAt: record.createdAt,
    amount: record.amount,
    productUnits: record.productUnits,
    currencyCode: record.currencyCode,
    payload: Map<String, Object?>.from(record.payload)
      ..['submission_may_have_completed'] =
          submissionMayHaveCompleted ??
          record.payload['submission_may_have_completed'] == true,
    syncError: syncError,
  );

  Future<void> _loadPendingIntoCart(PendingSaleRecord record) async {
    if (record.payload['submission_may_have_completed'] == true) {
      _showMessage(
        'Cette vente peut déjà avoir été reçue par le serveur. Synchronisez-la avant de la modifier.',
      );
      return;
    }
    final rawItems = record.payload['items'];
    if (rawItems is! List) {
      _showMessage('Les articles de cette vente en attente sont invalides.');
      return;
    }
    final lines = <_CartLine>[];
    for (final rawItem in rawItems) {
      if (rawItem is! Map) {
        _showMessage('Un article de cette vente en attente est invalide.');
        return;
      }
      final item = Map<String, dynamic>.from(rawItem);
      final variationId = item['variation_id'];
      final quantity = item['quantity'];
      final lotId = item['lot_no_line_id'];
      final serialNumbers = item['serial_numbers'];
      final overridePrice = item['unit_price_override'];
      final discountAmount = item['line_discount_amount'];
      final discountType = item['line_discount_type'];
      if (variationId is! int ||
          quantity is! num ||
          !quantity.isFinite ||
          quantity <= 0 ||
          (lotId != null && lotId is! int) ||
          (serialNumbers != null &&
              (serialNumbers is! List ||
                  !serialNumbers.every((serial) => serial is String))) ||
          (overridePrice != null && overridePrice is! num) ||
          (discountAmount != null && discountAmount is! num) ||
          (discountType != null && discountType is! String)) {
        _showMessage('Un article de cette vente en attente est invalide.');
        return;
      }
      CatalogProduct? product;
      for (final candidate in _catalogController.products) {
        if (candidate.variations.any(
          (variation) => variation.id == variationId,
        )) {
          product = candidate;
          break;
        }
      }
      if (product == null) {
        _showMessage(
          'Un produit de cette vente n’est pas disponible dans le catalogue local. Synchronisez le catalogue puis réessayez.',
        );
        return;
      }
      final variation = product.variations.firstWhere(
        (candidate) => candidate.id == variationId,
      );
      final lot = lotId == null
          ? null
          : variation.lots
                .where((candidate) => candidate.id == lotId)
                .firstOrNull;
      if (lotId != null && lot == null) {
        _showMessage(
          'Le lot de cette vente n’est plus présent dans le catalogue. Synchronisez puis réessayez.',
        );
        return;
      }
      final line = _CartLine(
        product: product,
        variation: variation,
        lot: lot,
        quantity: quantity.toDouble(),
        serialNumbersText: serialNumbers is List
            ? serialNumbers.cast<String>().join('\n')
            : '',
        priceOverride: (overridePrice as num?)?.toDouble(),
        discountType: discountType as String? ?? 'fixed',
        discountAmount: (discountAmount as num?)?.toDouble() ?? 0,
      );
      lines.add(line);
    }
    if (!mounted) {
      return;
    }

    final paymentItems = record.payload['payments'];
    final payments = <_PaymentLine>[];
    if (paymentItems is List) {
      for (final item in paymentItems) {
        if (item is! Map) {
          for (final payment in payments) {
            payment.dispose();
          }
          _showMessage('Un paiement de cette vente en attente est invalide.');
          return;
        }
        final payment = Map<String, dynamic>.from(item);
        final method = payment['method'];
        final amount = payment['amount'];
        if (method is! String || amount is! num || !amount.isFinite) {
          for (final line in payments) {
            line.dispose();
          }
          _showMessage('Un paiement de cette vente en attente est invalide.');
          return;
        }
        final line = _PaymentLine(method: method, amount: amount.toDouble())
          ..autoAmount = false;
        payments.add(line);
      }
    }
    final extras = record.payload['additional_charges'];
    final additionalCharges = <_AdditionalChargeLine>[];
    if (extras is List) {
      for (final item in extras) {
        if (item is! Map) {
          for (final payment in payments) {
            payment.dispose();
          }
          for (final charge in additionalCharges) {
            charge.dispose();
          }
          _showMessage('Un frais de cette vente en attente est invalide.');
          return;
        }
        final extra = Map<String, dynamic>.from(item);
        final label = extra['label'];
        final amount = extra['amount'];
        if (label is! String || amount is! num || !amount.isFinite) {
          for (final payment in payments) {
            payment.dispose();
          }
          for (final charge in additionalCharges) {
            charge.dispose();
          }
          _showMessage('Un frais de cette vente en attente est invalide.');
          return;
        }
        additionalCharges.add(
          _AdditionalChargeLine(label: label, amount: amount.toDouble()),
        );
      }
    }

    if (!await _suspendActiveCart() || !mounted) {
      for (final line in lines) {
        line.dispose();
      }
      for (final payment in payments) {
        payment.dispose();
      }
      for (final charge in additionalCharges) {
        charge.dispose();
      }
      return;
    }

    for (final payment in _payments) {
      payment.dispose();
    }
    for (final charge in _additionalCharges) {
      charge.dispose();
    }
    for (final line in _cart) {
      line.dispose();
    }
    setState(() {
      _cart = lines;
      _payments = payments;
      _additionalCharges = additionalCharges;
      final customerId = record.payload['customer_id'];
      _selectedCustomerId = customerId is int ? customerId : null;
      final discountType = record.payload['discount_type'];
      _discountType = discountType is String ? discountType : 'fixed';
      final discountAmount = record.payload['discount_amount'];
      _globalDiscountController.text = discountAmount is num
          ? '$discountAmount'
          : '';
      final taxRateId = record.payload['tax_rate_id'];
      _selectedTaxId = taxRateId is int ? taxRateId : null;
      final shipping = record.payload['shipping_charges'];
      _shippingController.text = shipping is num ? '$shipping' : '';
      _notesController.text = record.payload['notes'] as String? ?? '';
      _activeCartId = _newRequestUuid();
      _activeCartCreatedAt = DateTime.now();
      _activePendingSale = record;
      _selectedDestinationIndex = 2;
    });
    _changedCart();
  }

  Future<void> _changeQuantity(_CartLine line) async {
    final controller = TextEditingController(text: '${line.quantity}');
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifier la quantité'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Quantité'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context)
                    .pop(double.tryParse(controller.text.trim())),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !value.isFinite || value <= 0 || !mounted) {
      return;
    }
    setState(() => line.quantity = value);
    _changedCart();
  }

  Future<void> _editPrice(_CartLine line) async {
    final controller = TextEditingController(
      text: '${line.priceOverride ?? line.variation.price}',
    );
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifier le prix unitaire'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Prix TTC'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context)
                    .pop(double.tryParse(controller.text.trim())),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !value.isFinite || value <= 0 || !mounted) {
      return;
    }
    setState(() => line.priceOverride = value);
    _changedCart();
  }

  Future<void> _editLineDiscount(_CartLine line) async {
    var type = line.discountType;
    final controller = TextEditingController(
      text: line.discountAmount == 0 ? '' : '${line.discountAmount}',
    );
    final result = await showDialog<(String, double)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Remise sur la ligne'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(value: 'fixed', child: Text('Montant fixe')),
                  DropdownMenuItem(
                    value: 'percentage',
                    child: Text('Pourcentage'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => type = value);
                  }
                },
              ),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Remise'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final amount = double.tryParse(controller.text.trim()) ?? 0;
                Navigator.of(context).pop((type, amount));
              },
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || !result.$2.isFinite || result.$2 < 0 || !mounted) {
      return;
    }
    setState(() {
      line.discountType = result.$1;
      line.discountAmount = result.$2;
    });
    _changedCart();
  }

  Future<void> _showReceipt(PosReceipt receipt) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vente confirmée'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Reçu ${receipt.reference}'),
                Text('Client : ${receipt.customerName}'),
                const Divider(),
                for (final item in receipt.quote.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.name} × ${_formatQuantity(item.quantity)}\n'
                            'HT ${_formatAmount(item.subtotalExTax)}'
                            '${item.lotId == null ? '' : '\nLot #${item.lotId}'}'
                            '${item.serialNumbers.isEmpty ? '' : '\nN° série : ${item.serialNumbers.join(', ')}'}',
                          ),
                        ),
                        Text(_formatAmount(item.total)),
                      ],
                    ),
                  ),
                const Divider(),
                _summaryRow('Total', receipt.quote.total, strong: true),
                _summaryRow('Payé', receipt.paid),
                _summaryRow('Reste dû', receipt.due),
                const SizedBox(height: 8),
                Text('État : ${_paymentStatusLabel(receipt.paymentStatus)}'),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Terminé'),
          ),
        ],
      ),
    );
    if (mounted) {
      await _loadPendingSales();
    }
  }

  Future<void> _removeLine(_CartLine line) async {
    setState(() {
      _cart.remove(line);
      line.dispose();
    });
    _changedCart();
  }

  void _clearCart() {
    final previousCart = _cart;
    final previousPayments = _payments;
    final previousCharges = _additionalCharges;
    _cart = [];
    _activeCartId = null;
    _activeCartCreatedAt = null;
    _quote = null;
    _quoteError = null;
    _activePendingSale = null;
    _globalDiscountController.clear();
    _shippingController.clear();
    _notesController.clear();
    _selectedTaxId = null;
    _discountType = 'fixed';
    _payments = [];
    _additionalCharges = [];
    _selectedDestinationIndex = 0;
    final configuration = _configuration;
    if (configuration != null) {
      _initializePaymentMethods(configuration);
    }
    _disposeCartControllersAfterFrame(
      previousCart,
      previousPayments,
      previousCharges,
    );
  }

  void _disposeCartControllersAfterFrame(
    List<_CartLine> cart,
    List<_PaymentLine> payments,
    List<_AdditionalChargeLine> charges,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final line in cart) {
        line.dispose();
      }
      for (final payment in payments) {
        payment.dispose();
      }
      for (final charge in charges) {
        charge.dispose();
      }
    });
  }

  String _newRequestUuid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    final value = hex.join();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }

  String _formatAmount(double amount) {
    final configuration = _configuration;
    final currency = configuration?.currencySymbol.isNotEmpty == true
        ? configuration!.currencySymbol
        : configuration?.currencyCode ?? _session.businessCurrencyCode ?? '';
    return currency.isEmpty
        ? amount.toStringAsFixed(2)
        : '${amount.toStringAsFixed(2)} $currency';
  }

  String _variationLabel(CatalogVariation variation) {
    final name = variation.name.trim();
    return name.isEmpty || name == 'DUMMY'
        ? variation.sku ?? 'Variante ${variation.id}'
        : name;
  }

  String _paymentStatusLabel(String status) => switch (status) {
    'paid' => 'Payée',
    'partial' => 'Partiellement payée',
    'due' => 'À crédit',
    _ => status,
  };

  String _formatQuantity(double quantity) =>
      quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final cartUnits = _cart.fold<double>(
      0,
      (total, line) => total + line.quantity,
    );
    final displayedTotal = _quote?.total ?? _localEstimate;
    final registerOpen = _configuration?.registerOpen == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Point de vente'),
        actions: [
          IconButton(
            tooltip: 'Synchroniser les produits',
            onPressed: _catalogController.isSyncing
                ? null
                : () => unawaited(_catalogController.synchronize()),
            icon: _catalogController.isSyncing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          if (registerOpen)
            IconButton(
              tooltip: 'Créer un nouveau panier',
              onPressed: _isChangingCart ? null : _createSuspendedCart,
              icon: const Icon(Icons.add_shopping_cart),
            ),
          IconButton(
            tooltip: 'Scanner un code-barres',
            onPressed: _isChangingCart ? null : _openScanner,
            icon: const Icon(Icons.qr_code_scanner),
          ),
          if (_currentPendingSales.isNotEmpty)
            IconButton(
              tooltip: 'Synchroniser les ventes en attente',
              onPressed: _isSyncingPending ? null : _syncPendingSales,
              icon: _isSyncingPending
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Badge(
                      label: Text('${_currentPendingSales.length}'),
                      child: const Icon(Icons.sync),
                    ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Plus d’options',
            onSelected: (value) {
              if (value == 'dashboard') {
                widget.onOpenDashboard?.call();
              } else if (value == 'close_register') {
                unawaited(_closeCashRegister());
              }
            },
            itemBuilder: (context) => [
              if (widget.onOpenDashboard != null)
                const PopupMenuItem(
                  value: 'dashboard',
                  child: ListTile(
                    leading: Icon(Icons.dashboard_outlined),
                    title: Text('Tableau de bord'),
                  ),
                ),
              if (registerOpen && _configuration!.canCloseRegister)
                const PopupMenuItem(
                  value: 'close_register',
                  child: ListTile(
                    leading: Icon(Icons.lock_outline),
                    title: Text('Clôturer la caisse'),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: _isLoadingConfiguration && _configuration == null
          ? const Center(child: CircularProgressIndicator())
          : _configuration == null
          ? _configurationUnavailable()
          : !registerOpen
          ? _cashRegisterOpeningPage()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.point_of_sale,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Caisse ouverte — ${_configuration!.locationName}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_configurationError != null)
                  MaterialBanner(
                    content: Text(_configurationError!),
                    leading: const Icon(Icons.info_outline),
                    actions: [
                      TextButton(
                        onPressed: _isLoadingConfiguration
                            ? null
                            : () {
                                setState(() {
                                  _isLoadingConfiguration = true;
                                  _configurationError = null;
                                });
                                unawaited(_loadConfiguration());
                              },
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey(_selectedDestinationIndex),
                    child: _selectedDestination(),
                  ),
                ),
                if (_activeCartId != null)
                  SafeArea(
                    top: false,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, -2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_formatQuantity(cartUnits)} article(s)',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  _formatAmount(displayedTotal),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                if (_quote == null)
                                  Text(
                                    'Estimation locale non confirmée',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                              ],
                            ),
                          ),
                          if (_selectedDestinationIndex != 2)
                            FilledButton.icon(
                              onPressed: () =>
                                  setState(() => _selectedDestinationIndex = 2),
                              icon: const Icon(Icons.shopping_cart_checkout),
                              label: const Text('Voir la vente'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: registerOpen
          ? NavigationBar(
              selectedIndex: _selectedDestinationIndex,
              onDestinationSelected: (index) {
                unawaited(_selectDestination(index));
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.shopping_basket_outlined),
                  label: 'Paniers',
                ),
                NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  label: 'Produits',
                ),
                NavigationDestination(
                  icon: Icon(Icons.point_of_sale_outlined),
                  label: 'Vente',
                ),
              ],
            )
          : null,
    );
  }

  Widget _selectedDestination() => switch (_selectedDestinationIndex) {
    0 => _suspendedCartsTab(),
    1 => _productsTab(),
    _ => _cartTab(),
  };

  Future<void> _selectDestination(int index) async {
    if (_isChangingCart) {
      return;
    }
    if (index == _selectedDestinationIndex) {
      return;
    }
    if (index == 0 && _activeCartId != null) {
      setState(() => _isChangingCart = true);
      try {
        await _suspendActiveCart();
      } finally {
        if (mounted) {
          setState(() => _isChangingCart = false);
        }
      }
      return;
    }
    if (index != 0 && _activeCartId == null) {
      _showMessage('Créez ou ouvrez un panier avant de continuer la vente.');
      return;
    }
    if (mounted) {
      setState(() => _selectedDestinationIndex = index);
    }
  }

  Widget _configurationUnavailable() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _configurationError ?? 'Les options de caisse sont indisponibles.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _isLoadingConfiguration
                ? null
                : () {
                    setState(() {
                      _isLoadingConfiguration = true;
                      _configurationError = null;
                    });
                    unawaited(_loadConfiguration());
                  },
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    ),
  );

  Widget _cashRegisterOpeningPage() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.point_of_sale, size: 44),
                const SizedBox(height: 12),
                Text(
                  'Ouvrir une session de vente',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  _configuration!.requiresSingleRegister
                      ? 'Une autre session de caisse est ouverte. Fermez-la avant de continuer.'
                      : 'Emplacement : ${_configuration!.locationName}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _openingAmountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Fond de caisse initial',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                if (_configurationError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _configurationError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed:
                      _configuration!.requiresSingleRegister ||
                          widget.authController.isOffline ||
                          _isChangingRegister
                      ? null
                      : _openCashRegister,
                  icon: _isChangingRegister
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open),
                  label: const Text('Ouvrir la caisse et continuer'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _suspendedCartsTab() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Paniers suspendus',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            FilledButton.icon(
              onPressed: _isChangingCart ? null : _createSuspendedCart,
              icon: const Icon(Icons.add),
              label: const Text('Nouveau panier'),
            ),
          ],
        ),
      ),
      if (_currentPendingSales.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _pendingSalesCard(),
        ),
      Expanded(
        child: _isLoadingSuspendedCarts
            ? const Center(child: CircularProgressIndicator())
            : _suspendedCarts.isEmpty
            ? const Center(
                child: Text(
                  'Aucun panier suspendu. Créez un panier pour commencer une vente.',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                itemCount: _suspendedCarts.length,
                separatorBuilder: (context, index) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final cart = _suspendedCarts[index];
                  final updatedAt = cart.updatedAt.toLocal();
                  final date =
                      '${updatedAt.year.toString().padLeft(4, '0')}-'
                      '${updatedAt.month.toString().padLeft(2, '0')}-'
                      '${updatedAt.day.toString().padLeft(2, '0')} '
                      '${updatedAt.hour.toString().padLeft(2, '0')}:'
                      '${updatedAt.minute.toString().padLeft(2, '0')}';
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.shopping_basket_outlined),
                      ),
                      title: Text(
                        'Panier ${cart.id.length > 8 ? cart.id.substring(0, 8) : cart.id}',
                      ),
                      subtitle: Text(
                        '${_formatQuantity(cart.productUnits)} article(s) · '
                        '${_formatAmount(cart.estimatedTotal)} · $date',
                      ),
                      onTap: _isChangingCart
                          ? null
                          : () => _openSuspendedCart(cart),
                      trailing: IconButton(
                        tooltip: 'Supprimer le panier',
                        onPressed: _isChangingCart
                            ? null
                            : () => _deleteSuspendedCart(cart),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  );
                },
              ),
      ),
    ],
  );

  Widget _productsTab() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (_) => _searchLater(),
                decoration: InputDecoration(
                  labelText: 'Rechercher nom, SKU ou code-barres',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Scanner',
                    onPressed: _openScanner,
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            IconButton(
              tooltip: _showOnlyFavorites
                  ? 'Afficher tous les produits'
                  : 'Afficher les favoris',
              onPressed: () =>
                  setState(() => _showOnlyFavorites = !_showOnlyFavorites),
              icon: Icon(_showOnlyFavorites ? Icons.star : Icons.star_border),
            ),
          ],
        ),
      ),
      if (_catalogController.isSyncing) const LinearProgressIndicator(),
      if (_catalogController.error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            _catalogController.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (_catalogController.localError != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            _catalogController.localError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      Expanded(
        child: AnimatedBuilder(
          animation: _catalogController,
          builder: (context, _) {
            var products = _catalogController.products;
            if (_showOnlyFavorites) {
              products = products
                  .where(
                    (product) =>
                        _catalogController.favorites.contains(product.id),
                  )
                  .toList(growable: false);
            }
            if (_catalogController.isLoading && products.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (_catalogController.isSyncing && products.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (products.isEmpty) {
              return Center(
                child: Text(
                  _catalogController.searchTerm.isEmpty && !_showOnlyFavorites
                      ? 'Aucun produit disponible dans cet emplacement. Synchronisez le catalogue ou vérifiez vos autorisations.'
                      : 'Aucun produit correspondant.',
                  textAlign: TextAlign.center,
                ),
              );
            }
            final screenWidth = MediaQuery.sizeOf(context).width;
            final columns = screenWidth >= 1000
                ? 5
                : screenWidth >= 720
                ? 4
                : screenWidth >= 560
                ? 3
                : 2;
            return NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.metrics.extentAfter < 240 &&
                    _catalogController.hasMore &&
                    !_catalogController.isLoadingMore) {
                  unawaited(_catalogController.loadMore());
                }
                return false;
              },
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 80,
                ),
                itemCount: products.length,
                itemBuilder: (context, index) {
                  final product = products[index];
                  final variation = product.variations.firstOrNull;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      onTap: () => _chooseProduct(product),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                product.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    variation == null
                                        ? 'Prix indisponible'
                                        : _formatAmount(variation.price),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Icon(
                                  Icons.add_circle_outline,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _cartTab() {
    final configuration = _configuration;
    if (_isLoadingConfiguration && configuration == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (configuration == null) {
      return const Center(
        child: Text('Les options du point de vente sont indisponibles.'),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_currentPendingSales.isNotEmpty) _pendingSalesCard(),
        if (_cart.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('Le panier est vide.')),
            ),
          )
        else
          for (final line in _cart) _cartLineCard(line, configuration),
        if (_cart.isNotEmpty) ...[
          const SizedBox(height: 12),
          _customerSelector(configuration),
          const SizedBox(height: 12),
          if (configuration.canEditDiscount) _globalDiscountControls(),
          if (configuration.taxes.isNotEmpty) _taxSelector(configuration),
          _amountField(
            controller: _shippingController,
            label: 'Frais de livraison',
            icon: Icons.local_shipping_outlined,
          ),
          for (var index = 0; index < _additionalCharges.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _additionalCharges[index].labelController,
                      onChanged: (_) => _changedCart(),
                      decoration: const InputDecoration(
                        labelText: 'Frais supplémentaires',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _amountField(
                      controller: _additionalCharges[index].amountController,
                      label: 'Montant',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Supprimer les frais',
                    onPressed: () {
                      setState(() {
                        _additionalCharges.removeAt(index).dispose();
                      });
                      _changedCart();
                    },
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _additionalCharges.length >= 4
                  ? null
                  : () {
                      setState(
                        () => _additionalCharges.add(_AdditionalChargeLine()),
                      );
                      _changedCart();
                    },
              icon: const Icon(Icons.add),
              label: const Text('Ajouter des frais'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            onChanged: (_) => _changedCart(),
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Note de vente',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          _paymentsEditor(configuration),
          const SizedBox(height: 14),
          _totalsCard(),
          const SizedBox(height: 12),
          if (_quoteError != null)
            Text(
              _quoteError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!widget.authController.isOffline &&
              configuration.registerOpen &&
              configuration.subscriptionActive)
            FilledButton.icon(
              onPressed: _isSubmitting || _isQuoting ? null : _submitSale,
              icon: _isSubmitting || _isQuoting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(
                _isSubmitting ? 'Validation en cours…' : 'Valider la vente',
              ),
            )
          else
            OutlinedButton.icon(
              onPressed:
                  _isSubmitting ||
                      (!widget.authController.isOffline &&
                          (!configuration.registerOpen ||
                              !configuration.subscriptionActive))
                  ? null
                  : _submitSale,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Enregistrer en attente de validation'),
            ),
          if (widget.authController.isOffline)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Hors ligne : la vente sera conservée localement et ne sera pas considérée comme confirmée avant validation par TicketMarchand.',
              ),
            ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }

  Widget _pendingSalesCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ventes en attente',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              TextButton.icon(
                onPressed: _isSyncingPending ? null : _syncPendingSales,
                icon: const Icon(Icons.sync),
                label: const Text('Synchroniser'),
              ),
            ],
          ),
          for (final sale in _currentPendingSales)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_formatAmount(sale.amount)),
              subtitle: Text(
                sale.syncError ?? 'En attente de validation serveur',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: sale.payload['submission_may_have_completed'] == true
                    ? 'Synchronisez avant de modifier cette vente'
                    : 'Charger dans le panier',
                icon: const Icon(Icons.edit_note),
                onPressed: sale.payload['submission_may_have_completed'] == true
                    ? null
                    : () => _loadPendingIntoCart(sale),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _cartLineCard(_CartLine line, PosConfiguration configuration) {
    final canEditDiscount = configuration.canEditDiscount;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    line.product.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Supprimer',
                  onPressed: () => _removeLine(line),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            Text(_variationLabel(line.variation)),
            if (line.lot != null)
              Text(
                'Lot : ${line.lot!.lotNumber ?? '#${line.lot!.id}'}'
                '${line.lot!.expiresAt == null ? '' : ' · Expire le ${line.lot!.expiresAt}'}',
              ),
            if (line.product.requiresSerialNumber) ...[
              const SizedBox(height: 8),
              TextField(
                minLines: 1,
                maxLines: 4,
                keyboardType: TextInputType.multiline,
                controller: line.serialNumbersController,
                onChanged: (_) => _changedCart(),
                decoration: const InputDecoration(
                  labelText: 'IMEI / numéro de série (un par ligne)',
                  helperText:
                      'Un numéro distinct est requis pour chaque unité.',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                IconButton(
                  tooltip: 'Diminuer la quantité',
                  onPressed: () {
                    if (line.quantity <= 1) {
                      unawaited(_removeLine(line));
                    } else {
                      setState(() => line.quantity -= 1);
                      _changedCart();
                    }
                  },
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                InkWell(
                  onTap: () => _changeQuantity(line),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(_formatQuantity(line.quantity)),
                  ),
                ),
                IconButton(
                  tooltip: 'Augmenter la quantité',
                  onPressed: () {
                    setState(() => line.quantity += 1);
                    _changedCart();
                  },
                  icon: const Icon(Icons.add_circle_outline),
                ),
                Text(
                  _formatAmount(
                    (line.priceOverride ?? line.variation.price) *
                        line.quantity,
                  ),
                ),
                if (configuration.canEditPrice)
                  TextButton(
                    onPressed: () => _editPrice(line),
                    child: const Text('Prix'),
                  ),
                if (canEditDiscount)
                  TextButton(
                    onPressed: () => _editLineDiscount(line),
                    child: const Text('Remise'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _customerSelector(PosConfiguration configuration) => InputDecorator(
    decoration: const InputDecoration(
      labelText: 'Client',
      border: OutlineInputBorder(),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int?>(
        value: _selectedCustomerId,
        isExpanded: true,
        items: [
          const DropdownMenuItem<int?>(
            value: null,
            child: Text('Vente sans client'),
          ),
          for (final customer in configuration.customers)
            DropdownMenuItem<int?>(
              value: customer.id,
              child: Text(customer.name),
            ),
        ],
        onChanged: (value) {
          setState(() => _selectedCustomerId = value);
          _changedCart();
        },
      ),
    ),
  );

  Widget _globalDiscountControls() => Row(
    children: [
      Expanded(
        child: DropdownButtonFormField<String>(
          initialValue: _discountType,
          decoration: const InputDecoration(labelText: 'Remise globale'),
          items: const [
            DropdownMenuItem(value: 'fixed', child: Text('Montant fixe')),
            DropdownMenuItem(value: 'percentage', child: Text('Pourcentage')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _discountType = value);
              _changedCart();
            }
          },
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _amountField(
          controller: _globalDiscountController,
          label: _discountType == 'percentage' ? '%' : 'Montant',
        ),
      ),
    ],
  );

  Widget _taxSelector(PosConfiguration configuration) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Taxe de commande',
        border: OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _selectedTaxId,
          isExpanded: true,
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Aucune')),
            for (final tax in configuration.taxes)
              DropdownMenuItem<int?>(
                value: tax.id,
                child: Text('${tax.name} (${tax.amount} %)'),
              ),
          ],
          onChanged: (value) {
            setState(() => _selectedTaxId = value);
            _changedCart();
          },
        ),
      ),
    ),
  );

  Widget _amountField({
    required TextEditingController controller,
    required String label,
    IconData? icon,
  }) => TextField(
    controller: controller,
    onChanged: (_) => _changedCart(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      border: const OutlineInputBorder(),
    ),
  );

  Widget _paymentsEditor(PosConfiguration configuration) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Paiements',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          TextButton.icon(
            onPressed:
                _payments.length >= 8 || configuration.paymentMethods.isEmpty
                ? null
                : () {
                    setState(
                      () => _payments.add(
                        _PaymentLine(
                          method: configuration.paymentMethods.first.code,
                        ),
                      ),
                    );
                    _changedCart();
                  },
            icon: const Icon(Icons.add),
            label: const Text('Ajouter'),
          ),
        ],
      ),
      for (var index = 0; index < _payments.length; index++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _payments[index].method,
                  decoration: const InputDecoration(
                    labelText: 'Moyen',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final method in configuration.paymentMethods)
                      DropdownMenuItem(
                        value: method.code,
                        child: Text(method.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _payments[index].method = value);
                      _changedCart();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _payments[index].controller,
                  onChanged: (_) {
                    _payments[index].autoAmount = false;
                    setState(() {});
                    _changedCart();
                  },
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Montant',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Supprimer le paiement',
                onPressed: () {
                  setState(() {
                    _payments.removeAt(index).dispose();
                  });
                  _changedCart();
                },
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
        ),
      Text(
        'Laissez les paiements vides pour une vente à crédit; un client nominatif est requis.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

  Widget _totalsCard() {
    final quote = _quote;
    if (quote == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isQuoting) const LinearProgressIndicator(),
              const Text(
                'Estimation locale non confirmée. TicketMarchand recalculera les prix, taxes, promotions et remises avant validation.',
              ),
              const SizedBox(height: 8),
              _summaryRow('Estimation', _localEstimate, strong: true),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _summaryRow('Sous-total produits HT', quote.subtotalExTax),
            _summaryRow('Taxes produits', quote.lineTax),
            _summaryRow('Base TicketMarchand avant remise', quote.subtotal),
            _summaryRow('Remise globale', quote.discount),
            _summaryRow('Taxe de commande', quote.tax),
            _summaryRow('Livraison', quote.shipping),
            _summaryRow('Frais supplémentaires', quote.additionalCharges),
            const Divider(),
            _summaryRow('Total serveur', quote.total, strong: true),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Devis TicketMarchand — à reconfirmer à la vente'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, double value, {bool strong = false}) {
    final style = strong
        ? Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold)
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(_formatAmount(value), style: style),
        ],
      ),
    );
  }
}

class _CartLine {
  _CartLine({
    required this.product,
    required this.variation,
    this.lot,
    this.quantity = 1,
    this.priceOverride,
    this.discountType = 'fixed',
    this.discountAmount = 0,
    String serialNumbersText = '',
  }) : serialNumbersController = TextEditingController(text: serialNumbersText);

  final CatalogProduct product;
  final CatalogVariation variation;
  final CatalogLot? lot;
  final TextEditingController serialNumbersController;
  double quantity;
  double? priceOverride;
  String discountType;
  double discountAmount;

  String get serialNumbersText => serialNumbersController.text;

  void dispose() => serialNumbersController.dispose();
}

class _ProductSelection {
  const _ProductSelection({
    required this.variation,
    required this.quantity,
    required this.lot,
  });

  final CatalogVariation variation;
  final double quantity;
  final CatalogLot? lot;
}

class _PaymentLine {
  _PaymentLine({required this.method, double amount = 0})
    : controller = TextEditingController(
        text: amount == 0 ? '' : amount.toStringAsFixed(2),
      );

  String method;
  final TextEditingController controller;
  bool autoAmount = true;

  void dispose() => controller.dispose();
}

class _AdditionalChargeLine {
  _AdditionalChargeLine({String label = '', double amount = 0})
    : labelController = TextEditingController(text: label),
      amountController = TextEditingController(
        text: amount == 0 ? '' : amount.toString(),
      );

  final TextEditingController labelController;
  final TextEditingController amountController;

  void dispose() {
    labelController.dispose();
    amountController.dispose();
  }
}
