import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' as sqflite;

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

class ProductCatalogLocalPage {
  const ProductCatalogLocalPage({
    required this.products,
    required this.page,
    required this.hasMore,
  });

  final List<CatalogProduct> products;
  final int page;
  final bool hasMore;
}

class ProductCatalogRepository implements LocalBusinessDataResetCoordinator {
  ProductCatalogRepository({
    required this.storage,
    this.cacheDirectory,
    this.databaseFactory,
  });

  static const _favoritesKey = 'mytmpos.catalog.favorites.v1';
  static const _databaseName = 'mytmpos_catalog.db';
  final AuthSecretStorage storage;
  final Directory? cacheDirectory;
  final sqflite.DatabaseFactory? databaseFactory;
  Future<sqflite.Database>? _databaseFuture;

  Future<ProductCatalogCacheSnapshot?> loadCatalog(
    AuthSession session,
    int locationId,
  ) async {
    final database = await _database();
    final scope = _scope(session, locationId);
    final metadataRows = await database.query(
      'catalog_metadata',
      where: _scopeWhere,
      whereArgs: scope,
      limit: 1,
    );
    if (metadataRows.isEmpty) {
      return _migrateLegacyCatalog(session, locationId);
    }

    try {
      final metadata = metadataRows.single;
      final filters = ProductCatalogFilters.fromJson(
        _decodeObject(metadata['filters_json'], 'filters'),
      );
      final products =
          (await database.query(
                'catalog_products',
                columns: ['product_json'],
                where: _scopeWhere,
                whereArgs: scope,
                orderBy: 'normalized_name COLLATE NOCASE',
              ))
              .map(
                (row) => CatalogProduct.fromJson(
                  _decodeObject(row['product_json'], 'product'),
                ),
              )
              .toList(growable: false);
      final promotions = _decodeList(
        metadata['promotions_json'],
        'promotions',
      ).map((item) => CatalogPromotion.fromJson(item)).toList(growable: false);
      final recentlySold =
          _decodeList(metadata['recently_sold_json'], 'recently sold products')
              .map((item) => RecentlySoldProduct.fromJson(item))
              .toList(growable: false);
      final syncToken = metadata['sync_token'];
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
        'Le catalogue SQLite enregistré est invalide.',
        cause: error,
      );
    } on sqflite.DatabaseException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible de lire le catalogue SQLite.',
        cause: error,
      );
    }
  }

  Future<ProductCatalogLocalPage> searchCatalog(
    AuthSession session,
    int locationId, {
    required String search,
    required String searchBy,
    required int? categoryId,
    required int? brandId,
    required int page,
    int perPage = 40,
  }) async {
    final database = await _database();
    final scope = _scope(session, locationId);
    final normalizedSearch = search.trim().toLowerCase();
    final clauses = <String>[
      'server_url = ?',
      'user_id = ?',
      'business_id = ?',
      'location_id = ?',
      'is_active = 1',
    ];
    final arguments = <Object?>[...scope];

    if (categoryId != null) {
      clauses.add('(category_id = ? OR sub_category_id = ?)');
      arguments
        ..add(categoryId)
        ..add(categoryId);
    }
    if (brandId != null) {
      clauses.add('brand_id = ?');
      arguments.add(brandId);
    }
    if (normalizedSearch.isNotEmpty) {
      final skuCondition =
          "product_id IN (SELECT product_id FROM catalog_product_skus "
          'WHERE server_url = ? AND user_id = ? AND business_id = ? '
          "AND location_id = ? AND normalized_sku LIKE ? ESCAPE '!')";
      final skuArguments = <Object?>[
        ...scope,
        _containsPattern(normalizedSearch),
      ];
      if (searchBy == 'barcode') {
        clauses.add(
          'product_id IN (SELECT product_id FROM catalog_product_skus '
          'WHERE server_url = ? AND user_id = ? AND business_id = ? '
          'AND location_id = ? AND normalized_sku = ?)',
        );
        arguments
          ..addAll(scope)
          ..add(normalizedSearch);
      } else if (searchBy == 'sku') {
        clauses.add(skuCondition);
        arguments.addAll(skuArguments);
      } else if (searchBy == 'name') {
        clauses.add("normalized_name LIKE ? ESCAPE '!'");
        arguments.add(_containsPattern(normalizedSearch));
      } else {
        clauses.add("(normalized_name LIKE ? ESCAPE '!' OR $skuCondition)");
        arguments
          ..add(_containsPattern(normalizedSearch))
          ..addAll(skuArguments);
      }
    }

    final where = clauses.join(' AND ');
    final countRows = await database.rawQuery(
      'SELECT COUNT(*) AS result_count FROM catalog_products WHERE $where',
      arguments,
    );
    final total = (countRows.single['result_count'] as int?) ?? 0;
    final offset = (page - 1) * perPage;
    final rows = await database.query(
      'catalog_products',
      columns: ['product_json'],
      where: where,
      whereArgs: arguments,
      orderBy: 'normalized_name COLLATE NOCASE, product_id',
      limit: perPage,
      offset: offset,
    );

    return ProductCatalogLocalPage(
      products: List.unmodifiable(
        rows.map(
          (row) => CatalogProduct.fromJson(
            _decodeObject(row['product_json'], 'product'),
          ),
        ),
      ),
      page: page,
      hasMore: offset + rows.length < total,
    );
  }

  Future<void> saveCatalog(
    AuthSession session,
    int locationId, {
    required Iterable<CatalogProduct> products,
    required ProductCatalogFilters filters,
    required Iterable<CatalogPromotion> promotions,
    required Iterable<RecentlySoldProduct> recentlySold,
    required String? syncToken,
  }) async {
    final database = await _database();
    final scope = _scope(session, locationId);
    final productList = products.toList(growable: false);
    final timestamp = DateTime.now().toIso8601String();
    try {
      await database.transaction((transaction) async {
        await transaction.delete(
          'catalog_product_skus',
          where: _scopeWhere,
          whereArgs: scope,
        );
        await transaction.delete(
          'catalog_products',
          where: _scopeWhere,
          whereArgs: scope,
        );
        final batch = transaction.batch();
        for (final product in productList) {
          batch.insert('catalog_products', {
            ..._scopeMap(session, locationId),
            'product_id': product.id,
            'name': product.name,
            'normalized_name': product.name.trim().toLowerCase(),
            'sku': product.sku,
            'category_id': product.category?.id,
            'sub_category_id': product.subCategory?.id,
            'brand_id': product.brand?.id,
            'is_active': product.isActive ? 1 : 0,
            'product_json': jsonEncode(product.toJson()),
          });
          final skus = <String>{
            if (product.sku != null && product.sku!.trim().isNotEmpty)
              product.sku!.trim().toLowerCase(),
            for (final variation in product.variations)
              if (variation.sku != null && variation.sku!.trim().isNotEmpty)
                variation.sku!.trim().toLowerCase(),
          };
          for (final sku in skus) {
            batch.insert('catalog_product_skus', {
              ..._scopeMap(session, locationId),
              'product_id': product.id,
              'normalized_sku': sku,
            });
          }
        }
        await batch.commit(noResult: true);
        await transaction.insert('catalog_metadata', {
          ..._scopeMap(session, locationId),
          'sync_token': syncToken,
          'filters_json': jsonEncode(filters.toJson()),
          'promotions_json': jsonEncode(
            promotions.map((promotion) => promotion.toJson()).toList(),
          ),
          'recently_sold_json': jsonEncode(
            recentlySold.map((product) => product.toJson()).toList(),
          ),
          'updated_at': timestamp,
        }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      });
    } on sqflite.DatabaseException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible d’enregistrer le catalogue SQLite.',
        cause: error,
      );
    }
  }

  Future<void> close() async {
    final databaseFuture = _databaseFuture;
    _databaseFuture = null;
    if (databaseFuture != null) {
      await (await databaseFuture).close();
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
    try {
      final database = await _database();
      await database.transaction((transaction) async {
        await transaction.delete('catalog_product_skus');
        await transaction.delete('catalog_products');
        await transaction.delete('catalog_metadata');
      });
      final legacyFile = File(
        path.join(
          (cacheDirectory ?? Directory.systemTemp).path,
          'mytmpos_catalog_cache.json',
        ),
      );
      if (await legacyFile.exists()) {
        await legacyFile.delete();
      }
      final imageDirectory = cacheDirectory ?? Directory.systemTemp;
      if (await imageDirectory.exists()) {
        await for (final entry in imageDirectory.list(followLinks: false)) {
          final fileName = entry.path.split(Platform.pathSeparator).last;
          if (entry is File && fileName.startsWith(_productImageCachePrefix)) {
            await entry.delete();
          }
        }
      }
      await storage.delete(_favoritesKey);
    } on sqflite.DatabaseException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible d’effacer les données du catalogue SQLite.',
        cause: error,
      );
    } on FileSystemException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible d’effacer les données du catalogue local.',
        cause: error,
      );
    }
  }

  Future<sqflite.Database> _database() async {
    return _databaseFuture ??= _openDatabase();
  }

  Future<ProductCatalogCacheSnapshot?> _migrateLegacyCatalog(
    AuthSession session,
    int locationId,
  ) async {
    final directory = cacheDirectory ?? Directory.systemTemp;
    final file = File(path.join(directory.path, 'mytmpos_catalog_cache.json'));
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
      final syncToken = decoded['sync_token'];
      if (syncToken != null && syncToken is! String) {
        throw const FormatException('Saved product sync token is invalid.');
      }

      final snapshot = ProductCatalogCacheSnapshot(
        products: List.unmodifiable(
          (decoded['products'] as List)
              .map(
                (item) => CatalogProduct.fromJson(_asObject(item, 'product')),
              )
              .toList(growable: false),
        ),
        filters: ProductCatalogFilters.fromJson(
          _asObject(decoded['filters'], 'filters'),
        ),
        promotions: List.unmodifiable(
          (decoded['promotions'] as List)
              .map(
                (item) =>
                    CatalogPromotion.fromJson(_asObject(item, 'promotion')),
              )
              .toList(growable: false),
        ),
        recentlySold: List.unmodifiable(
          (decoded['recently_sold'] as List)
              .map(
                (item) => RecentlySoldProduct.fromJson(
                  _asObject(item, 'recently sold product'),
                ),
              )
              .toList(growable: false),
        ),
        syncToken: syncToken as String?,
      );
      await saveCatalog(
        session,
        locationId,
        products: snapshot.products,
        filters: snapshot.filters,
        promotions: snapshot.promotions,
        recentlySold: snapshot.recentlySold,
        syncToken: snapshot.syncToken,
      );
      return snapshot;
    } on FormatException catch (error) {
      throw ProductCatalogStorageException(
        'Le catalogue local enregistré est invalide.',
        cause: error,
      );
    } on FileSystemException catch (error) {
      throw ProductCatalogStorageException(
        'Impossible de migrer le catalogue local vers SQLite.',
        cause: error,
      );
    }
  }

  Future<sqflite.Database> _openDatabase() async {
    final factory = databaseFactory ?? sqflite.databaseFactory;
    final customDirectory = cacheDirectory;
    final databasePath = customDirectory == null
        ? path.join(await sqflite.getDatabasesPath(), _databaseName)
        : path.join(customDirectory.path, _databaseName);
    return factory.openDatabase(
      databasePath,
      options: sqflite.OpenDatabaseOptions(
        version: 1,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE catalog_products (
              server_url TEXT NOT NULL,
              user_id INTEGER NOT NULL,
              business_id INTEGER NOT NULL,
              location_id INTEGER NOT NULL,
              product_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              normalized_name TEXT NOT NULL,
              sku TEXT,
              category_id INTEGER,
              sub_category_id INTEGER,
              brand_id INTEGER,
              is_active INTEGER NOT NULL,
              product_json TEXT NOT NULL,
              PRIMARY KEY (server_url, user_id, business_id, location_id, product_id)
            )
          ''');
          await database.execute('''
            CREATE TABLE catalog_product_skus (
              server_url TEXT NOT NULL,
              user_id INTEGER NOT NULL,
              business_id INTEGER NOT NULL,
              location_id INTEGER NOT NULL,
              product_id INTEGER NOT NULL,
              normalized_sku TEXT NOT NULL,
              PRIMARY KEY (server_url, user_id, business_id, location_id, product_id, normalized_sku)
            )
          ''');
          await database.execute('''
            CREATE TABLE catalog_metadata (
              server_url TEXT NOT NULL,
              user_id INTEGER NOT NULL,
              business_id INTEGER NOT NULL,
              location_id INTEGER NOT NULL,
              sync_token TEXT,
              filters_json TEXT NOT NULL,
              promotions_json TEXT NOT NULL,
              recently_sold_json TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              PRIMARY KEY (server_url, user_id, business_id, location_id)
            )
          ''');
          await database.execute(
            'CREATE INDEX catalog_products_name_idx ON catalog_products '
            '(server_url, user_id, business_id, location_id, normalized_name)',
          );
          await database.execute(
            'CREATE INDEX catalog_products_category_idx ON catalog_products '
            '(server_url, user_id, business_id, location_id, category_id, brand_id)',
          );
          await database.execute(
            'CREATE INDEX catalog_product_skus_lookup_idx ON catalog_product_skus '
            '(server_url, user_id, business_id, location_id, normalized_sku)',
          );
        },
      ),
    );
  }

  List<Object?> _scope(AuthSession session, int locationId) => [
    session.serverUrl,
    session.userId,
    session.businessId,
    locationId,
  ];

  Map<String, Object?> _scopeMap(AuthSession session, int locationId) => {
    'server_url': session.serverUrl,
    'user_id': session.userId,
    'business_id': session.businessId,
    'location_id': locationId,
  };

  static const _scopeWhere =
      'server_url = ? AND user_id = ? AND business_id = ? AND location_id = ?';

  String _containsPattern(String value) =>
      '%${value.replaceAll('!', '!!').replaceAll('%', '!%').replaceAll('_', '!_')}%';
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

Map<String, dynamic> _decodeObject(Object? value, String field) {
  if (value is! String) {
    throw FormatException('Saved catalog $field is invalid.');
  }
  return _asObject(jsonDecode(value), field);
}

List<Map<String, dynamic>> _decodeList(Object? value, String field) {
  if (value is! String) {
    throw FormatException('Saved catalog $field is invalid.');
  }
  final decoded = jsonDecode(value);
  if (decoded is! List) {
    throw FormatException('Saved catalog $field is invalid.');
  }
  return decoded.map((item) => _asObject(item, field)).toList(growable: false);
}
