import 'package:flutter/foundation.dart';

import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../../../core/auth/auth_session_controller.dart';
import '../data/product_catalog_repository.dart';
import '../domain/product_catalog_models.dart';

class ProductCatalogController extends ChangeNotifier {
  ProductCatalogController({
    required this.authController,
    required this.repository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthSessionController authController;
  final ProductCatalogRepository repository;
  final DateTime Function() _clock;

  List<CatalogProduct> products = const [];
  List<CatalogProduct> _cachedProducts = const [];
  ProductCatalogFilters filters = const ProductCatalogFilters(
    categories: [],
    brands: [],
  );
  List<CatalogPromotion> promotions = const [];
  List<RecentlySoldProduct> recentlySold = const [];
  Set<int> favorites = const {};
  bool isLoading = false;
  bool isLoadingMore = false;
  bool isSyncing = false;
  bool hasMore = false;
  String? error;
  String? localError;
  String searchTerm = '';
  String searchBy = 'any';
  int? selectedCategoryId;
  int? selectedBrandId;
  int _currentPage = 1;
  int _searchRevision = 0;

  bool get hasFilters =>
      searchTerm.isNotEmpty ||
      selectedCategoryId != null ||
      selectedBrandId != null;

  Future<void> initialize() async {
    await _loadLocalData();
    await synchronize();
  }

  Future<void> _loadLocalData() async {
    final session = authController.session;
    final location = authController.selectedWorkLocation;
    if (session == null || location == null) {
      error = 'Aucun emplacement de travail n’est sélectionné.';
      notifyListeners();
      return;
    }

    try {
      final cached = await repository.loadCatalog(session, location.id);
      if (cached != null) {
        _cachedProducts = cached.products;
        products = cached.products;
        filters = cached.filters;
        promotions = cached.promotions;
        recentlySold = cached.recentlySold;
      }
      favorites = await repository.loadFavorites(session, location.id);
    } on ProductCatalogStorageException catch (exception) {
      localError = exception.message;
    } on AuthSessionStorageException catch (exception) {
      localError = exception.message;
    }
    notifyListeners();
  }

  Future<void> synchronize() async {
    if (isSyncing) {
      return;
    }
    final session = authController.session;
    final location = authController.selectedWorkLocation;
    if (session == null || location == null) {
      error = 'Aucun emplacement de travail n’est sélectionné.';
      notifyListeners();
      return;
    }

    isSyncing = true;
    error = null;
    notifyListeners();
    try {
      final existing = await repository.loadCatalog(session, location.id);
      final isFullSync = existing?.syncToken == null;
      final synchronizedProducts = <int, CatalogProduct>{
        if (!isFullSync)
          for (final product in existing!.products) product.id: product,
      };
      final syncSince = existing?.syncToken;
      var firstPage = true;
      var pageNumber = 1;
      ProductCatalogPage? latest;
      String? completedSyncToken;

      do {
        final response = await authController.fetchCatalog(
          page: pageNumber,
          perPage: 100,
          updatedSince: isFullSync ? null : syncSince,
        );
        final page = ProductCatalogPage.fromJson(response);
        latest = page;
        if (firstPage) {
          completedSyncToken = page.syncToken;
          firstPage = false;
        }
        for (final product in page.products) {
          if (product.isActive) {
            synchronizedProducts[product.id] = product;
          } else {
            synchronizedProducts.remove(product.id);
          }
        }
        pageNumber++;
        if (!page.hasMore) {
          break;
        }
      } while (true);

      final completed = latest;
      final syncToken = completedSyncToken;
      if (syncToken == null) {
        throw const FormatException('Le catalogue du serveur est vide.');
      }
      final sortedProducts = synchronizedProducts.values.toList()
        ..sort(
          (left, right) =>
              left.name.toLowerCase().compareTo(right.name.toLowerCase()),
        );
      await repository.saveCatalog(
        session,
        location.id,
        products: sortedProducts,
        filters: completed.filters,
        promotions: completed.promotions,
        recentlySold: completed.recentlySold,
        syncToken: syncToken,
      );
      _cachedProducts = List.unmodifiable(sortedProducts);
      filters = completed.filters;
      promotions = completed.promotions;
      recentlySold = completed.recentlySold;
      await _applyCurrentFilters();
    } on AuthNetworkException catch (exception) {
      error = exception.message;
      await _restoreCachedProducts();
    } on AuthTransportException catch (exception) {
      error = exception.message;
      await _restoreCachedProducts();
    } on AuthApiException catch (exception) {
      error = exception.message;
      if (exception.statusCode >= 500) {
        await _restoreCachedProducts();
      } else {
        products = const [];
      }
    } on AuthProtocolException catch (exception) {
      error = exception.message;
      products = const [];
    } on AuthSessionStorageException catch (exception) {
      localError = exception.message;
      await _restoreCachedProducts();
    } on FormatException catch (exception) {
      error = exception.message;
      await _restoreCachedProducts();
    } on ProductCatalogStorageException catch (exception) {
      localError = exception.message;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> search({
    String? value,
    String? mode,
    int? categoryId,
    int? brandId,
  }) async {
    final revision = ++_searchRevision;
    searchTerm = (value ?? searchTerm).trim();
    searchBy = mode ?? searchBy;
    selectedCategoryId = categoryId;
    selectedBrandId = brandId;
    _currentPage = 1;
    isLoadingMore = false;

    if (!hasFilters) {
      isLoading = false;
      products = _cachedProducts;
      hasMore = false;
      notifyListeners();
      return;
    }

    final session = authController.session;
    final location = authController.selectedWorkLocation;
    if (session == null || location == null) {
      isLoading = false;
      error = 'Aucun emplacement de travail n’est sélectionné.';
      products = const [];
      notifyListeners();
      return;
    }

    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final page = await repository.searchCatalog(
        session,
        location.id,
        search: searchTerm,
        searchBy: searchBy,
        categoryId: selectedCategoryId,
        brandId: selectedBrandId,
        page: 1,
        perPage: 40,
      );
      if (revision != _searchRevision) {
        return;
      }
      products = page.products;
      hasMore = page.hasMore;
      _currentPage = page.page;
    } on ProductCatalogStorageException catch (exception) {
      if (revision != _searchRevision) {
        return;
      }
      localError = exception.message;
      products = const [];
      hasMore = false;
    } finally {
      if (revision == _searchRevision) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    if (!hasMore || isLoadingMore || isLoading) {
      return;
    }
    final revision = _searchRevision;
    isLoadingMore = true;
    notifyListeners();
    try {
      final session = authController.session;
      final location = authController.selectedWorkLocation;
      if (session == null || location == null) {
        return;
      }
      final page = await repository.searchCatalog(
        session,
        location.id,
        search: searchTerm,
        searchBy: searchBy,
        categoryId: selectedCategoryId,
        brandId: selectedBrandId,
        page: _currentPage + 1,
        perPage: 40,
      );
      if (revision != _searchRevision) {
        return;
      }
      final combined = <int, CatalogProduct>{
        for (final product in products) product.id: product,
        for (final product in page.products) product.id: product,
      };
      products = combined.values.toList();
      hasMore = page.hasMore;
      _currentPage = page.page;
    } on ProductCatalogStorageException catch (exception) {
      if (revision != _searchRevision) {
        return;
      }
      localError = exception.message;
      hasMore = false;
    } finally {
      if (revision == _searchRevision) {
        isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleFavorite(int productId) async {
    final session = authController.session;
    final location = authController.selectedWorkLocation;
    if (session == null || location == null) {
      throw StateError('A work location must be selected first.');
    }
    final updated = Set<int>.from(favorites);
    if (!updated.add(productId)) {
      updated.remove(productId);
    }
    await repository.saveFavorites(session, location.id, updated);
    favorites = Set.unmodifiable(updated);
    notifyListeners();
  }

  List<CatalogPromotion> promotionsFor(
    CatalogProduct product,
    CatalogVariation variation,
  ) {
    final now = _clock();
    return promotions
        .where(
          (promotion) =>
              !promotion.startsAt.isAfter(now) &&
              !promotion.endsAt.isBefore(now) &&
              promotion.appliesTo(product, variation),
        )
        .toList(growable: false);
  }

  Future<void> _restoreCachedProducts() async {
    try {
      final session = authController.session;
      final location = authController.selectedWorkLocation;
      if (session == null || location == null) {
        return;
      }
      final cached = await repository.loadCatalog(session, location.id);
      if (cached == null) {
        return;
      }
      _cachedProducts = cached.products;
      filters = cached.filters;
      promotions = cached.promotions;
      recentlySold = cached.recentlySold;
      final localPage = await repository.searchCatalog(
        session,
        location.id,
        search: searchTerm,
        searchBy: searchBy,
        categoryId: selectedCategoryId,
        brandId: selectedBrandId,
        page: 1,
      );
      products = localPage.products;
      hasMore = localPage.hasMore;
      _currentPage = localPage.page;
    } on ProductCatalogStorageException catch (exception) {
      localError ??= exception.message;
    } on AuthSessionStorageException catch (exception) {
      localError ??= exception.message;
    }
  }

  Future<void> _applyCurrentFilters() async {
    if (hasFilters) {
      await search(
        value: searchTerm,
        mode: searchBy,
        categoryId: selectedCategoryId,
        brandId: selectedBrandId,
      );
    } else {
      products = _cachedProducts;
    }
  }
}
