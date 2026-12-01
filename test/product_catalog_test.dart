import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_models.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';
import 'package:mytmpos/features/products/data/product_catalog_repository.dart';
import 'package:mytmpos/features/products/domain/product_catalog_models.dart';

void main() {
  final generatedAt = DateTime.utc(2026, 11, 30, 14);

  test('parses product variations, stock, lots, promotions and components', () {
    final page = ProductCatalogPage.fromJson(_catalogJson(generatedAt));
    final product = page.products.single;
    final variation = product.variations.single;

    expect(product.name, 'Café');
    expect(variation.sku, 'CAF-001');
    expect(variation.price, 1250);
    expect(variation.stock, 8);
    expect(variation.lots.single.lotNumber, 'LOT-26');
    expect(variation.components.single.productName, 'Grains');
    expect(page.promotions.single.appliesTo(product, variation), isTrue);
    expect(page.syncToken, generatedAt.toIso8601String());
  });

  test('matches scanned codes by exact product or variation SKU', () {
    final product = ProductCatalogPage.fromJson(_catalogJson(generatedAt))
        .products
        .single;

    expect(product.matchesBarcode('CAF'), isTrue);
    expect(product.matchesBarcode('CAF-001'), isTrue);
    expect(product.matchesBarcode('CAF-00'), isFalse);
  });

  test(
    'catalog and favorites are scoped to the signed-in user and location',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mytmpos-catalog-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final storage = _MemorySecretStorage();
      final repository = ProductCatalogRepository(
        storage: storage,
        cacheDirectory: directory,
      );
      final page = ProductCatalogPage.fromJson(_catalogJson(generatedAt));
      final session = _session();

      await repository.saveCatalog(
        session,
        9,
        products: page.products,
        filters: page.filters,
        promotions: page.promotions,
        recentlySold: page.recentlySold,
        syncToken: page.syncToken,
      );
      await repository.saveFavorites(session, 9, {1});

      expect(
        (await repository.loadCatalog(session, 9))?.products.single.name,
        'Café',
      );
      expect(await repository.loadCatalog(_session(userId: 18), 9), isNull);
      expect(await repository.loadCatalog(session, 10), isNull);
      expect(await repository.loadFavorites(_session(userId: 18), 9), isEmpty);
      expect(await repository.loadFavorites(session, 9), {1});
    },
  );

  test(
    'full local reset removes catalog, image cache and scoped favorites',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mytmpos-catalog-reset-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final storage = _MemorySecretStorage();
      final repository = ProductCatalogRepository(
        storage: storage,
        cacheDirectory: directory,
      );
      final page = ProductCatalogPage.fromJson(_catalogJson(generatedAt));
      final session = _session();

      await repository.saveCatalog(
        session,
        9,
        products: page.products,
        filters: page.filters,
        promotions: page.promotions,
        recentlySold: page.recentlySold,
        syncToken: page.syncToken,
      );
      await repository.saveFavorites(session, 9, {1});
      final image = File(
        '${directory.path}${Platform.pathSeparator}mytmpos_product_test.png',
      );
      final unrelated = File(
        '${directory.path}${Platform.pathSeparator}unrelated.png',
      );
      await image.writeAsBytes([1, 2, 3]);
      await unrelated.writeAsBytes([4, 5, 6]);

      await repository.clearLocalBusinessData();

      expect(await repository.loadCatalog(session, 9), isNull);
      expect(await storage.read('mytmpos.catalog.favorites.v1'), isNull);
      expect(await image.exists(), isFalse);
      expect(await unrelated.exists(), isTrue);
    },
  );
}

Map<String, dynamic> _catalogJson(DateTime generatedAt) => {
  'items': [
    {
      'id': 1,
      'name': 'Café',
      'type': 'combo',
      'sku': 'CAF',
      'image_url': null,
      'description': 'Café en grains',
      'updated_at': generatedAt.toIso8601String(),
      'is_active': true,
      'is_saleable': true,
      'tracks_stock': true,
      'requires_serial_number': false,
      'category': {'id': 3, 'name': 'Boissons', 'parent_id': null},
      'sub_category': null,
      'brand': {'id': 4, 'name': 'Maison'},
      'units': [
        {
          'id': 5,
          'name': 'Sachet',
          'short_name': 'sac',
          'allow_decimal': false,
          'base_unit_id': null,
          'base_unit_multiplier': null,
        },
      ],
      'variations': [
        {
          'id': 2,
          'name': '250 g',
          'template_name': 'Format',
          'sku': 'CAF-001',
          'price': 1250,
          'price_source': 'default',
          'stock': 8,
          'lots': [
            {
              'id': 10,
              'lot_number': 'LOT-26',
              'expires_at': '2027-01-31',
              'available_quantity': 8,
            },
          ],
          'components': [
            {
              'variation_id': 7,
              'product_id': 6,
              'product_name': 'Grains',
              'product_sku': 'GRA',
              'variation_name': 'Arabica',
              'sku': 'GRA-01',
              'quantity': 1,
              'unit_id': 5,
            },
          ],
        },
      ],
    },
  ],
  'filters': {
    'categories': [
      {'id': 3, 'name': 'Boissons', 'parent_id': null},
    ],
    'brands': [
      {'id': 4, 'name': 'Maison', 'parent_id': null},
    ],
  },
  'promotions': [
    {
      'id': 12,
      'name': 'Offre café',
      'brand_id': 4,
      'category_id': null,
      'variation_ids': [2],
      'type': 'percentage',
      'amount': 10,
      'starts_at': generatedAt
          .subtract(const Duration(days: 1))
          .toIso8601String(),
      'ends_at': generatedAt.add(const Duration(days: 1)).toIso8601String(),
      'priority': 1,
    },
  ],
  'recently_sold': [
    {
      'id': 1,
      'name': 'Café',
      'sku': 'CAF',
      'image_url': null,
      'sold_at': generatedAt.toIso8601String(),
    },
  ],
  'meta': {
    'page': 1,
    'per_page': 30,
    'total': 1,
    'last_page': 1,
    'has_more': false,
    'sync_token': generatedAt.toIso8601String(),
  },
};

AuthSession _session({int userId = 17, int businessId = 4}) => AuthSession(
  serverUrl: 'https://store.example.com',
  sessionId: 'session-id',
  deviceId: 8,
  deviceUuid: 'fc3c4a22-74f9-4c4a-a9c2-7a808a310e82',
  deviceName: 'MyTMPOS Android',
  devicePlatform: 'android',
  accessToken: List.filled(64, 'a').join(),
  refreshToken: List.filled(64, 'r').join(),
  accessExpiresAt: DateTime.utc(2026, 11, 30, 14, 15),
  refreshExpiresAt: DateTime.utc(2026, 12, 30, 14),
  lastValidatedAt: DateTime.utc(2026, 11, 30, 14),
  lastValidatedLocalAt: DateTime.utc(2026, 11, 30, 14),
  offlineGraceDays: 30,
  userId: userId,
  username: 'cashier',
  fullName: 'Camille Marchand',
  businessId: businessId,
  businessName: 'Boutique centrale',
  businessCurrencyCode: 'XAF',
  subscriptionActive: true,
  subscriptionExpiresAt: null,
  permissions: const ['dashboard.data', 'location.9'],
  locations: const [AuthLocation(id: 9, name: 'Boutique centre')],
  canManageBusinessDevices: false,
);

class _MemorySecretStorage implements AuthSecretStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<Map<String, String>> readAll() async => Map.from(values);

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}
