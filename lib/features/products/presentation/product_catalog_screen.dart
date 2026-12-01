import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../application/product_catalog_controller.dart';
import '../data/product_catalog_repository.dart';
import '../domain/product_catalog_models.dart';
import 'product_barcode_scanner_screen.dart';

class ProductCatalogScreen extends StatefulWidget {
  const ProductCatalogScreen({
    required this.authController,
    required this.repository,
    super.key,
  });

  final AuthSessionController authController;
  final ProductCatalogRepository repository;

  @override
  State<ProductCatalogScreen> createState() => _ProductCatalogScreenState();
}

class _ProductCatalogScreenState extends State<ProductCatalogScreen>
    with WidgetsBindingObserver {
  late final ProductCatalogController _controller = ProductCatalogController(
    authController: widget.authController,
    repository: widget.repository,
  );
  late final ProductImageCache _imageCache = ProductImageCache(
    serverUrl: widget.authController.session!.serverUrl,
  );
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _showOnlyFavorites = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.synchronize());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebounce?.cancel();
    _searchController.dispose();
    _controller.dispose();
    _imageCache.close();
    super.dispose();
  }

  void _searchLater({String? mode}) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      if (mounted) {
        unawaited(
          _controller.search(
            value: _searchController.text,
            mode: mode,
            categoryId: _controller.selectedCategoryId,
            brandId: _controller.selectedBrandId,
          ),
        );
      }
    });
  }

  Future<void> _toggleFavorite(int productId) async {
    try {
      await _controller.toggleFavorite(productId);
    } on AuthSessionStorageException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _openProduct(CatalogProduct product) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailsScreen(
          product: product,
          controller: _controller,
          imageCache: _imageCache,
          session: widget.authController.session!,
        ),
      ),
    );
  }

  Future<void> _openBarcodeScanner() async {
    final product = await Navigator.of(context).push<CatalogProduct>(
      MaterialPageRoute<CatalogProduct>(
        builder: (_) => ProductBarcodeScannerScreen(onLookup: _lookupBarcode),
      ),
    );
    if (product != null && mounted) {
      _openProduct(product);
    }
  }

  Future<ProductBarcodeLookupResult> _lookupBarcode(String code) async {
    _searchController.text = code;
    await _controller.search(
      value: code,
      mode: 'barcode',
      categoryId: null,
      brandId: null,
    );
    for (final product in _controller.products) {
      if (product.matchesBarcode(code)) {
        return ProductBarcodeLookupResult.found(product);
      }
    }
    final error = _controller.error;
    return error == null
        ? const ProductBarcodeLookupResult.notFound()
        : ProductBarcodeLookupResult.failed(error);
  }

  String _formatAmount(double amount, AuthSession session) {
    final symbol = session.businessCurrencySymbol;
    final currency = symbol != null && symbol.isNotEmpty
        ? symbol
        : session.businessCurrencyCode ?? '';
    return currency.isEmpty
        ? amount.toStringAsFixed(2)
        : '${amount.toStringAsFixed(2)} $currency';
  }

  List<CatalogProduct> _visibleProducts() {
    if (!_showOnlyFavorites) {
      return _controller.products;
    }
    return _controller.products
        .where((product) => _controller.favorites.contains(product.id))
        .toList(growable: false);
  }

  Widget _searchControls(
    BuildContext context,
    AppLocalizations strings,
    ProductCatalogController controller,
  ) {
    return Column(
      children: [
        TextField(
          controller: _searchController,
          onChanged: (_) => _searchLater(),
          textInputAction: TextInputAction.search,
          onSubmitted: (value) => unawaited(
            controller.search(
              value: value,
              categoryId: controller.selectedCategoryId,
              brandId: controller.selectedBrandId,
            ),
          ),
          decoration: InputDecoration(
            labelText: strings.text('productSearch'),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: strings.text('cancel'),
                    onPressed: () {
                      _searchController.clear();
                      unawaited(
                        controller.search(
                          value: '',
                          categoryId: controller.selectedCategoryId,
                          brandId: controller.selectedBrandId,
                        ),
                      );
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey(controller.searchBy),
          initialValue: controller.searchBy,
          decoration: InputDecoration(
            labelText: strings.text('productSearchMode'),
          ),
          items: [
            DropdownMenuItem(
              value: 'any',
              child: Text(strings.text('productSearchAny')),
            ),
            DropdownMenuItem(
              value: 'name',
              child: Text(strings.text('productSearchName')),
            ),
            DropdownMenuItem(
              value: 'sku',
              child: Text(strings.text('productSearchSku')),
            ),
            DropdownMenuItem(
              value: 'barcode',
              child: Text(strings.text('productSearchBarcode')),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              _searchLater(mode: value);
            }
          },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int?>(
          key: ValueKey('catalog-category-${controller.selectedCategoryId}'),
          initialValue: controller.selectedCategoryId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: strings.text('productCategory'),
          ),
          items: [
            DropdownMenuItem<int?>(
              value: null,
              child: Text(strings.text('allCategories')),
            ),
            for (final category in controller.filters.categories)
              DropdownMenuItem<int?>(
                value: category.id,
                child: Text(category.name),
              ),
          ],
          onChanged: (value) => unawaited(
            controller.search(
              value: _searchController.text,
              categoryId: value,
              brandId: controller.selectedBrandId,
            ),
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int?>(
          key: ValueKey('catalog-brand-${controller.selectedBrandId}'),
          initialValue: controller.selectedBrandId,
          isExpanded: true,
          decoration: InputDecoration(labelText: strings.text('productBrand')),
          items: [
            DropdownMenuItem<int?>(
              value: null,
              child: Text(strings.text('allBrands')),
            ),
            for (final brand in controller.filters.brands)
              DropdownMenuItem<int?>(value: brand.id, child: Text(brand.name)),
          ],
          onChanged: (value) => unawaited(
            controller.search(
              value: _searchController.text,
              categoryId: controller.selectedCategoryId,
              brandId: value,
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: Text(strings.text('productFavorites')),
            selected: _showOnlyFavorites,
            avatar: const Icon(Icons.star_outline),
            onSelected: (value) => setState(() => _showOnlyFavorites = value),
          ),
        ),
      ],
    );
  }

  Widget _recentlySold(
    BuildContext context,
    AppLocalizations strings,
    ProductCatalogController controller,
  ) {
    if (controller.recentlySold.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            strings.text('productRecentlySold'),
            style: theme.textTheme.titleMedium,
          ),
        ),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: controller.recentlySold.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final recent = controller.recentlySold[index];
              return SizedBox(
                width: 132,
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      final product = controller.products
                          .where((item) => item.id == recent.id)
                          .firstOrNull;
                      if (product != null) {
                        _openProduct(product);
                      } else if (recent.sku != null) {
                        _searchController.text = recent.sku!;
                        unawaited(
                          controller.search(
                            value: recent.sku,
                            mode: 'sku',
                            categoryId: controller.selectedCategoryId,
                            brandId: controller.selectedBrandId,
                          ),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            recent.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          if (recent.sku != null)
                            Text(
                              recent.sku!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _productTile(
    BuildContext context,
    AppLocalizations strings,
    AuthSession session,
    CatalogProduct product,
    ProductCatalogController controller,
  ) {
    final theme = Theme.of(context);
    final favorite = controller.favorites.contains(product.id);
    final prices = product.variations.map((item) => item.price).toList();
    final priceText = prices.isEmpty
        ? ''
        : prices.reduce((a, b) => a < b ? a : b) ==
              prices.reduce((a, b) => a > b ? a : b)
        ? _formatAmount(prices.first, session)
        : '${_formatAmount(prices.reduce((a, b) => a < b ? a : b), session)} – ${_formatAmount(prices.reduce((a, b) => a > b ? a : b), session)}';
    final stockTotal = product.tracksStock
        ? product.variations.fold<double>(
            0,
            (total, variant) => total + (variant.stock ?? 0),
          )
        : null;

    return Card(
      child: ListTile(
        leading: ProductCachedImage(
          product: product,
          imageCache: _imageCache,
          size: 54,
        ),
        title: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (product.sku != null)
              Text('${strings.text('productSku')}: ${product.sku}'),
            if (product.category != null) Text(product.category!.name),
            if (!product.isSaleable) Text(strings.text('productNonSaleable')),
            if (stockTotal != null)
              Text(
                '${strings.text('productStock')}: ${stockTotal.toStringAsFixed(2)}',
              )
            else
              Text(strings.text('productNoStockTracking')),
            if (priceText.isNotEmpty)
              Text('${strings.text('productPrice')}: $priceText'),
          ],
        ),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: strings.text(
            favorite ? 'productRemoveFavorite' : 'productFavorite',
          ),
          onPressed: () => unawaited(_toggleFavorite(product.id)),
          icon: Icon(
            favorite ? Icons.star : Icons.star_outline,
            color: favorite ? theme.colorScheme.tertiary : null,
          ),
        ),
        onTap: () => _openProduct(product),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final session = widget.authController.session!;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('productCatalog')),
        actions: [
          IconButton(
            tooltip: strings.text('scannerTitle'),
            onPressed: _openBarcodeScanner,
            icon: const Icon(Icons.qr_code_scanner),
          ),
          IconButton(
            tooltip: strings.text('productRefresh'),
            onPressed: _controller.isSyncing
                ? null
                : () => unawaited(_controller.synchronize()),
            icon: _controller.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final visibleProducts = _visibleProducts();
            return RefreshIndicator(
              onRefresh: _controller.synchronize,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _searchControls(context, strings, _controller),
                  if (_controller.error != null)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _controller.products.isEmpty
                              ? '${strings.text('productLoadError')} ${_controller.error}'
                              : '${strings.text('productOfflineMode')} ${_controller.error}',
                        ),
                      ),
                    ),
                  if (_controller.localError != null)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '${strings.text('productLocalCacheError')} ${_controller.localError}',
                        ),
                      ),
                    ),
                  _recentlySold(context, strings, _controller),
                  if (_controller.isLoading && visibleProducts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (visibleProducts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Text(strings.text('productNoResults')),
                      ),
                    )
                  else
                    for (final product in visibleProducts)
                      _productTile(
                        context,
                        strings,
                        session,
                        product,
                        _controller,
                      ),
                  if (_controller.hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton(
                        onPressed: _controller.isLoadingMore
                            ? null
                            : _controller.loadMore,
                        child: _controller.isLoadingMore
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(strings.text('loadMore')),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class ProductDetailsScreen extends StatelessWidget {
  const ProductDetailsScreen({
    required this.product,
    required this.controller,
    required this.imageCache,
    required this.session,
    super.key,
  });

  final CatalogProduct product;
  final ProductCatalogController controller;
  final ProductImageCache imageCache;
  final AuthSession session;

  String _amount(BuildContext context, double value) {
    final currency = session.businessCurrencySymbol?.isNotEmpty == true
        ? session.businessCurrencySymbol
        : session.businessCurrencyCode;
    return currency == null || currency.isEmpty
        ? value.toStringAsFixed(2)
        : '${value.toStringAsFixed(2)} $currency';
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('productDetails'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ProductCachedImage(
              product: product,
              imageCache: imageCache,
              size: 180,
            ),
          ),
          const SizedBox(height: 12),
          Text(product.name, style: theme.textTheme.headlineSmall),
          if (product.sku != null)
            Text('${strings.text('productSku')}: ${product.sku}'),
          if (product.category != null)
            Text(
              '${strings.text('productCategory')}: ${product.category!.name}',
            ),
          if (product.subCategory != null) Text(product.subCategory!.name),
          if (product.brand != null)
            Text('${strings.text('productBrand')}: ${product.brand!.name}'),
          if (!product.isSaleable)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                strings.text('productNonSaleable'),
                style: TextStyle(color: theme.colorScheme.tertiary),
              ),
            ),
          if (product.description?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(product.description!),
            ),
          if (product.requiresSerialNumber)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                strings.text('productSerialRequired'),
                style: TextStyle(color: theme.colorScheme.tertiary),
              ),
            ),
          _sectionTitle(context, strings.text('productUnits')),
          for (final unit in product.units)
            ListTile(
              dense: true,
              leading: const Icon(Icons.straighten),
              title: Text('${unit.name} (${unit.shortName})'),
              subtitle: unit.baseUnitMultiplier == null
                  ? null
                  : Text('× ${unit.baseUnitMultiplier}'),
            ),
          _sectionTitle(context, strings.text('productVariations')),
          for (final variant in product.variations)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        if (variant.templateName?.isNotEmpty == true)
                          variant.templateName!,
                        if (variant.name.isNotEmpty) variant.name,
                      ].join(' · '),
                      style: theme.textTheme.titleMedium,
                    ),
                    if (variant.sku != null)
                      Text('${strings.text('productSku')}: ${variant.sku}'),
                    Text(
                      '${strings.text('productPrice')}: ${_amount(context, variant.price)} · ${strings.text(variant.priceSource == 'price_group' ? 'productPriceGroup' : 'productDefaultPrice')}',
                    ),
                    Text(
                      variant.stock == null
                          ? strings.text('productNoStockTracking')
                          : '${strings.text('productStock')}: ${variant.stock!.toStringAsFixed(2)}',
                    ),
                    ..._promotions(
                      context,
                      strings,
                      controller.promotionsFor(product, variant),
                    ),
                    if (variant.lots.isNotEmpty) ...[
                      _sectionTitle(context, strings.text('productLots')),
                      for (final lot in variant.lots)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: Text(
                            '${strings.text('productLotNumber')}: ${lot.lotNumber ?? '—'}',
                          ),
                          subtitle: lot.expiresAt == null
                              ? null
                              : Text(
                                  '${strings.text('productExpiresAt')}: ${_formatDate(context, lot.expiresAt!)}',
                                ),
                          trailing: Text(
                            lot.availableQuantity.toStringAsFixed(2),
                          ),
                        ),
                    ],
                    if (variant.components.isNotEmpty) ...[
                      _sectionTitle(
                        context,
                        strings.text('productComboComponents'),
                      ),
                      for (final component in variant.components)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.widgets_outlined),
                          title: Text(component.productName),
                          subtitle: Text(
                            '${component.variationName}${component.sku == null ? '' : ' · ${component.sku}'}',
                          ),
                          trailing: Text('× ${component.quantity}'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _promotions(
    BuildContext context,
    AppLocalizations strings,
    List<CatalogPromotion> promotions,
  ) {
    if (promotions.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(strings.text('productNoPromotion')),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          strings.text('productPromotion'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      for (final promotion in promotions)
        ListTile(
          dense: true,
          leading: const Icon(Icons.local_offer_outlined),
          title: Text(promotion.name),
          subtitle: Text(
            '${promotion.type == 'percentage' ? strings.text('productDiscountPercent').replaceFirst('{amount}', promotion.amount.toString()) : strings.text('productDiscountFixed').replaceFirst('{amount}', _amount(context, promotion.amount))} · ${strings.text('productPromotionUntil').replaceFirst('{date}', _formatDate(context, promotion.endsAt.toIso8601String()))}',
          ),
        ),
    ];
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  String _formatDate(BuildContext context, String value) {
    final date = DateTime.tryParse(value);
    return date == null
        ? value
        : MaterialLocalizations.of(context).formatMediumDate(date.toLocal());
  }
}

class ProductCachedImage extends StatefulWidget {
  const ProductCachedImage({
    required this.product,
    required this.imageCache,
    required this.size,
    super.key,
  });

  final CatalogProduct product;
  final ProductImageCache imageCache;
  final double size;

  @override
  State<ProductCachedImage> createState() => _ProductCachedImageState();
}

class _ProductCachedImageState extends State<ProductCachedImage> {
  late Future<File?> _image;

  @override
  void initState() {
    super.initState();
    _image = widget.imageCache.load(widget.product);
  }

  @override
  void didUpdateWidget(covariant ProductCachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.product.updatedAt != widget.product.updatedAt ||
        oldWidget.product.imageUrl != widget.product.imageUrl) {
      _image = widget.imageCache.load(widget.product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return SizedBox.square(
      dimension: widget.size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: FutureBuilder<File?>(
          future: _image,
          builder: (context, snapshot) {
            if (snapshot.data != null) {
              return Image.file(
                snapshot.data!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholder(strings),
              );
            }
            if (snapshot.hasError) {
              return Tooltip(
                message: snapshot.error.toString(),
                child: _placeholder(strings),
              );
            }
            return _placeholder(strings, loading: true);
          },
        ),
      ),
    );
  }

  Widget _placeholder(AppLocalizations strings, {bool loading = false}) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Tooltip(
                message: strings.text('productNoImage'),
                child: const Icon(Icons.image_not_supported_outlined),
              ),
      ),
    );
  }
}
