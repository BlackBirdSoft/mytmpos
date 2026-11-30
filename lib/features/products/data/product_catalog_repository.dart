import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../../app/app_settings_controller.dart';
import '../../../core/auth/auth_api_service.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../domain/product_catalog_models.dart';

const _productImageCachePrefix = 'mytmpos_product_';

class ProductCatalogCacheSnapshot {
  const ProductCatalogCacheSnapshot({
    required this.products,
    required this.filters,
    required this.promotions,
    required this.recentlySold,
    required this.syncToken,
  });

  final List<CatalogProduct> products;
  final ProductCatalogFilters filters;
  final List<CatalogPromotion> promotions;
  final List<RecentlySoldProduct> recentlySold;
  final String? syncToken;
}

class ProductCatalogRepository implements LocalBusinessDataResetCoordinator {
  ProductCatalogRepository({required this.storage, Directory? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? Directory.systemTemp;

  static const _favoritesKey = 'mytmpos.catalog.favorites.v1';
  final AuthSecretStorage storage;
  final Directory _cacheDirectory;

  File _catalogFile() => File(
    '${_cacheDirectory.path}${Platform.pathSeparator}mytmpos_catalog_cache.json',
  );

  Future<ProductCatalogCacheSnapshot?> loadCatalog(
    AuthSession session,
    int locationId,
  ) async {
    final file = _catalogFile();
    if (!await file.exists()) {
      return null;
    }

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic> ||
          decoded['server_url'] is! String ||
          decoded['user_id'] is! int ||
          decoded['business_id'] is! int ||
          decoded['location_id'] is! int ||
          decoded['products'] is! List ||
          decoded['filters'] is! Map ||
          decoded['promotions'] is! List ||
          decoded['recently_sold'] is! List) {
        throw const FormatException('Saved product catalog is invalid.');
      }

      if (decoded['server_url'] != session.serverUrl ||
          decoded['user_id'] != session.userId ||
          decoded['business_id'] != session.businessId ||
          decoded['location_id'] != locationId) {
        return null;
      }

      final filters = ProductCatalogFilters.fromJson(
        Map<String, dynamic>.from(decoded['filters'] as Map),
      );
      final products = (decoded['products'] as List)
          .map((item) => CatalogProduct.fromJson(_asObject(item, 'product')))
          .toList(growable: false);
      final promotions = (decoded['promotions'] as List)
          .map(
            (item) => CatalogPromotion.fromJson(_asObject(item, 'promotion')),
          )
          .toList(growable: false);
      final recentlySold = (decoded['recently_sold'] as List)
          .map(
            (item) => RecentlySoldProduct.fromJson(
              _asObject(item, 'recently sold product'),
            ),
          )
          .toList(growable: false);
      final syncToken = decoded['sync_token'];
      if (syncToken != null && syncToken is! String) {
        throw const FormatException('Saved product sync token is invalid.');
      }

      return ProductCatalogCacheSnapshot(
        products: List.unmodifiable(products),
        filters: filters,
        promotions: List.unmodifiable(promotions),
        recentlySold: List.unmodifiable(recentlySold),
        syncToken: syncToken as String?,
      );
    } on FormatException catch (error) {
      throw ProductCatalogStorageException(
        'Le catalogue local enregistré est invalide.',
        cause: error,
      );
    } on FileSystemException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible de lire le catalogue local.',
        cause: error,
      );
    }
  }

  Future<void> saveCatalog(
    AuthSession session,
    int locationId, {
    required Iterable<CatalogProduct> products,
    required ProductCatalogFilters filters,
    required Iterable<CatalogPromotion> promotions,
    required Iterable<RecentlySoldProduct> recentlySold,
    required String syncToken,
  }) async {
    final data = {
      'server_url': session.serverUrl,
      'user_id': session.userId,
      'business_id': session.businessId,
      'location_id': locationId,
      'sync_token': syncToken,
      'products': products.map((product) => product.toJson()).toList(),
      'filters': filters.toJson(),
      'promotions': promotions.map((promotion) => promotion.toJson()).toList(),
      'recently_sold': recentlySold.map((product) => product.toJson()).toList(),
    };

    try {
      await _cacheDirectory.create(recursive: true);
      await _catalogFile().writeAsString(jsonEncode(data), flush: true);
    } on FileSystemException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible d’enregistrer le catalogue local.',
        cause: error,
      );
    }
  }

  Future<Set<int>> loadFavorites(AuthSession session, int locationId) async {
    final raw = await storage.read(_favoritesKey);
    if (raw == null) {
      return <int>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['server_url'] is! String ||
          decoded['user_id'] is! int ||
          decoded['business_id'] is! int ||
          decoded['location_id'] is! int ||
          decoded['product_ids'] is! List ||
          !(decoded['product_ids'] as List).every(
            (id) => id is int && id > 0,
          )) {
        throw const FormatException('Saved product favorites are invalid.');
      }
      if (decoded['server_url'] != session.serverUrl ||
          decoded['user_id'] != session.userId ||
          decoded['business_id'] != session.businessId ||
          decoded['location_id'] != locationId) {
        return <int>{};
      }
      return Set<int>.unmodifiable(
        (decoded['product_ids'] as List).cast<int>(),
      );
    } on FormatException catch (error) {
      throw ProductCatalogStorageException(
        'Les favoris locaux sont illisibles.',
        cause: error,
      );
    }
  }

  Future<void> saveFavorites(
    AuthSession session,
    int locationId,
    Set<int> productIds,
  ) async {
    await storage.write(
      _favoritesKey,
      jsonEncode({
        'server_url': session.serverUrl,
        'user_id': session.userId,
        'business_id': session.businessId,
        'location_id': locationId,
        'product_ids': productIds.toList()..sort(),
      }),
    );
  }

  @override
  Future<bool> hasUnsynchronizedOperations() async => false;

  @override
  Future<void> clearLocalBusinessData() async {
    final file = _catalogFile();
    try {
      if (await file.exists()) {
        await file.delete();
      }
      if (await _cacheDirectory.exists()) {
        await for (final entry in _cacheDirectory.list(followLinks: false)) {
          final fileName = entry.path.split(Platform.pathSeparator).last;
          if (entry is File && fileName.startsWith(_productImageCachePrefix)) {
            await entry.delete();
          }
        }
      }
      await storage.delete(_favoritesKey);
    } on FileSystemException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible d’effacer les données du catalogue local.',
        cause: error,
      );
    }
  }
}

class ProductImageCache {
  ProductImageCache({
    required this.serverUrl,
    Directory? cacheDirectory,
    HttpClient? client,
  }) : _cacheDirectory = cacheDirectory ?? Directory.systemTemp,
       _client = client ?? HttpClient();

  final String serverUrl;
  final Directory _cacheDirectory;
  final HttpClient _client;
  static const _maxImageBytes = 5 * 1024 * 1024;
  static const _timeout = Duration(seconds: 15);
  static final _sha256 = Sha256();

  Future<File?> load(CatalogProduct product) async {
    final imageUrl = product.imageUrl;
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }

    final imageUri = _resolveImageUri(imageUrl);
    final scopeDigest = await _digest(serverUrl);
    final urlDigest = await _digest(imageUri.toString());
    final extension = _extension(imageUri);
    final imagePrefix =
        '$_productImageCachePrefix${scopeDigest.substring(0, 12)}_${product.id}_';
    final file = File(
      '${_cacheDirectory.path}${Platform.pathSeparator}$imagePrefix${product.updatedAt.microsecondsSinceEpoch}_${urlDigest.substring(0, 12)}$extension',
    );
    if (await file.exists() && await file.length() > 0) {
      return file;
    }

    try {
      final request = await _client.getUrl(imageUri).timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw ProductImageException(
          'Le serveur a refusé le chargement de la photo (${response.statusCode}).',
        );
      }
      final contentType = response.headers.contentType?.mimeType;
      if (!_allowedImageType(contentType)) {
        throw const ProductImageException(
          'Le format de la photo du produit n’est pas pris en charge.',
        );
      }
      if (response.contentLength > _maxImageBytes) {
        throw const ProductImageException(
          'La photo du produit dépasse la taille maximale autorisée.',
        );
      }

      final bytes = BytesBuilder(copy: false);
      var length = 0;
      await for (final chunk in response.timeout(_timeout)) {
        length += chunk.length;
        if (length > _maxImageBytes) {
          throw const ProductImageException(
            'La photo du produit dépasse la taille maximale autorisée.',
          );
        }
        bytes.add(chunk);
      }
      await _cacheDirectory.create(recursive: true);
      await for (final entry in _cacheDirectory.list(followLinks: false)) {
        final fileName = entry.path.split(Platform.pathSeparator).last;
        if (entry is File &&
            fileName.startsWith(imagePrefix) &&
            entry.path != file.path) {
          await entry.delete();
        }
      }
      await file.writeAsBytes(bytes.takeBytes(), flush: true);
      return file;
    } on ProductImageException {
      rethrow;
    } on SocketException catch (error) {
      throw ProductImageException(
        'La photo du produit est temporairement inaccessible.',
        cause: error,
      );
    } on HttpException catch (error) {
      throw ProductImageException(
        'Le téléchargement de la photo a échoué.',
        cause: error,
      );
    } on FileSystemException catch (error) {
      throw ProductImageException(
        'Impossible de mettre la photo du produit en cache.',
        cause: error,
      );
    } on TimeoutException catch (error) {
      throw ProductImageException(
        'Le chargement de la photo du produit a expiré.',
        cause: error,
      );
    }
  }

  void close() => _client.close(force: true);

  Uri _resolveImageUri(String imageUrl) {
    final baseUri = Uri.parse(serverUrl);
    final input = Uri.parse(imageUrl);
    final resolved = input.hasScheme ? input : baseUri.resolveUri(input);
    if (!AuthTransportPolicy.allows(baseUri) ||
        resolved.host != baseUri.host ||
        resolved.port != baseUri.port ||
        resolved.scheme != baseUri.scheme ||
        resolved.userInfo.isNotEmpty ||
        !resolved.path.startsWith('/uploads/')) {
      throw const ProductImageException(
        'L’adresse de la photo ne correspond pas au serveur TicketMarchand.',
      );
    }
    return resolved;
  }

  Future<String> _digest(String value) async {
    final digest = await _sha256.hash(utf8.encode(value));
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  String _extension(Uri uri) {
    final lastSegment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final dot = lastSegment.lastIndexOf('.');
    final extension = dot < 0 ? '' : lastSegment.substring(dot).toLowerCase();
    return const {'.jpg', '.jpeg', '.png', '.webp', '.gif'}.contains(extension)
        ? extension
        : '.img';
  }

  bool _allowedImageType(String? type) => const {
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
  }.contains(type);
}

class ProductCatalogStorageException implements Exception {
  const ProductCatalogStorageException(this.message, {this.cause});

  final String message;
  final Object? cause;
}

class ProductImageException implements Exception {
  const ProductImageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

Map<String, dynamic> _asObject(Object? value, String field) {
  if (value is! Map) {
    throw FormatException('Saved catalog $field is invalid.');
  }
  return Map<String, dynamic>.from(value);
}
