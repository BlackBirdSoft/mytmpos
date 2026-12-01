class ProductCatalogPage {
  const ProductCatalogPage({
    required this.products,
    required this.filters,
    required this.promotions,
    required this.recentlySold,
    required this.page,
    required this.perPage,
    required this.total,
    required this.lastPage,
    required this.hasMore,
    required this.syncToken,
  });

  final List<CatalogProduct> products;
  final ProductCatalogFilters filters;
  final List<CatalogPromotion> promotions;
  final List<RecentlySoldProduct> recentlySold;
  final int page;
  final int perPage;
  final int total;
  final int lastPage;
  final bool hasMore;
  final String syncToken;

  factory ProductCatalogPage.fromJson(Map<String, dynamic> json) {
    final meta = _object(json, 'meta');
    final items = _list(json, 'items')
        .map((item) => CatalogProduct.fromJson(_asObject(item)))
        .toList(growable: false);
    final promotions = _list(json, 'promotions')
        .map((item) => CatalogPromotion.fromJson(_asObject(item)))
        .toList(growable: false);
    final recentlySold = _list(json, 'recently_sold')
        .map((item) => RecentlySoldProduct.fromJson(_asObject(item)))
        .toList(growable: false);

    return ProductCatalogPage(
      products: List.unmodifiable(items),
      filters: ProductCatalogFilters.fromJson(_object(json, 'filters')),
      promotions: List.unmodifiable(promotions),
      recentlySold: List.unmodifiable(recentlySold),
      page: _integer(meta, 'page'),
      perPage: _integer(meta, 'per_page'),
      total: _integer(meta, 'total'),
      lastPage: _integer(meta, 'last_page'),
      hasMore: _boolean(meta, 'has_more'),
      syncToken: _string(meta, 'sync_token'),
    );
  }
}

class ProductCatalogFilters {
  const ProductCatalogFilters({required this.categories, required this.brands});

  final List<CatalogFilterOption> categories;
  final List<CatalogFilterOption> brands;

  factory ProductCatalogFilters.fromJson(Map<String, dynamic> json) =>
      ProductCatalogFilters(
        categories: List.unmodifiable(
          _list(
            json,
            'categories',
          ).map((item) => CatalogFilterOption.fromJson(_asObject(item))),
        ),
        brands: List.unmodifiable(
          _list(
            json,
            'brands',
          ).map((item) => CatalogFilterOption.fromJson(_asObject(item))),
        ),
      );

  Map<String, Object?> toJson() => {
    'categories': categories.map((item) => item.toJson()).toList(),
    'brands': brands.map((item) => item.toJson()).toList(),
  };
}

class CatalogFilterOption {
  const CatalogFilterOption({
    required this.id,
    required this.name,
    this.parentId,
  });

  final int id;
  final String name;
  final int? parentId;

  factory CatalogFilterOption.fromJson(Map<String, dynamic> json) {
    final parentId = json['parent_id'];
    if (parentId != null && parentId is! int) {
      throw const FormatException('Catalog filter parent ID is invalid.');
    }
    return CatalogFilterOption(
      id: _integer(json, 'id'),
      name: _string(json, 'name'),
      parentId: parentId as int?,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'parent_id': parentId,
  };
}

class CatalogProduct {
  const CatalogProduct({
    required this.id,
    required this.name,
    required this.type,
    required this.sku,
    required this.imageUrl,
    required this.description,
    required this.updatedAt,
    required this.isActive,
    required this.isSaleable,
    required this.tracksStock,
    required this.requiresSerialNumber,
    required this.category,
    required this.subCategory,
    required this.brand,
    required this.units,
    required this.variations,
  });

  final int id;
  final String name;
  final String type;
  final String? sku;
  final String? imageUrl;
  final String? description;
  final DateTime updatedAt;
  final bool isActive;
  final bool isSaleable;
  final bool tracksStock;
  final bool requiresSerialNumber;
  final CatalogFilterOption? category;
  final CatalogFilterOption? subCategory;
  final CatalogFilterOption? brand;
  final List<CatalogUnit> units;
  final List<CatalogVariation> variations;

  bool matchesBarcode(String code) {
    final normalizedCode = code.trim();
    return sku == normalizedCode ||
        variations.any((variation) => variation.sku == normalizedCode);
  }

  factory CatalogProduct.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    final subCategory = json['sub_category'];
    final brand = json['brand'];
    return CatalogProduct(
      id: _integer(json, 'id'),
      name: _string(json, 'name'),
      type: _string(json, 'type'),
      sku: _optionalString(json, 'sku'),
      imageUrl: _optionalString(json, 'image_url'),
      description: _optionalString(json, 'description'),
      updatedAt: DateTime.parse(_string(json, 'updated_at')),
      isActive: _boolean(json, 'is_active'),
      isSaleable: _boolean(json, 'is_saleable'),
      tracksStock: _boolean(json, 'tracks_stock'),
      requiresSerialNumber: _boolean(json, 'requires_serial_number'),
      category: category == null
          ? null
          : CatalogFilterOption.fromJson(_asObject(category)),
      subCategory: subCategory == null
          ? null
          : CatalogFilterOption.fromJson(_asObject(subCategory)),
      brand: brand == null
          ? null
          : CatalogFilterOption.fromJson(_asObject(brand)),
      units: List.unmodifiable(
        _list(
          json,
          'units',
        ).map((item) => CatalogUnit.fromJson(_asObject(item))),
      ),
      variations: List.unmodifiable(
        _list(
          json,
          'variations',
        ).map((item) => CatalogVariation.fromJson(_asObject(item))),
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'sku': sku,
    'image_url': imageUrl,
    'description': description,
    'updated_at': updatedAt.toIso8601String(),
    'is_active': isActive,
    'is_saleable': isSaleable,
    'tracks_stock': tracksStock,
    'requires_serial_number': requiresSerialNumber,
    'category': category?.toJson(),
    'sub_category': subCategory?.toJson(),
    'brand': brand?.toJson(),
    'units': units.map((unit) => unit.toJson()).toList(),
    'variations': variations.map((variation) => variation.toJson()).toList(),
  };
}

class CatalogUnit {
  const CatalogUnit({
    required this.id,
    required this.name,
    required this.shortName,
    required this.allowDecimal,
    required this.baseUnitId,
    required this.baseUnitMultiplier,
  });

  final int id;
  final String name;
  final String shortName;
  final bool allowDecimal;
  final int? baseUnitId;
  final double? baseUnitMultiplier;

  factory CatalogUnit.fromJson(Map<String, dynamic> json) {
    final baseUnitId = json['base_unit_id'];
    if (baseUnitId != null && baseUnitId is! int) {
      throw const FormatException('Catalog unit base ID is invalid.');
    }
    return CatalogUnit(
      id: _integer(json, 'id'),
      name: _string(json, 'name'),
      shortName: _string(json, 'short_name'),
      allowDecimal: _boolean(json, 'allow_decimal'),
      baseUnitId: baseUnitId as int?,
      baseUnitMultiplier: _optionalNumber(json, 'base_unit_multiplier'),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'short_name': shortName,
    'allow_decimal': allowDecimal,
    'base_unit_id': baseUnitId,
    'base_unit_multiplier': baseUnitMultiplier,
  };
}

class CatalogVariation {
  const CatalogVariation({
    required this.id,
    required this.name,
    required this.templateName,
    required this.sku,
    required this.price,
    required this.priceSource,
    required this.stock,
    required this.lots,
    required this.components,
  });

  final int id;
  final String name;
  final String? templateName;
  final String? sku;
  final double price;
  final String priceSource;
  final double? stock;
  final List<CatalogLot> lots;
  final List<CatalogComponent> components;

  factory CatalogVariation.fromJson(Map<String, dynamic> json) {
    return CatalogVariation(
      id: _integer(json, 'id'),
      name: _string(json, 'name'),
      templateName: _optionalString(json, 'template_name'),
      sku: _optionalString(json, 'sku'),
      price: _number(json, 'price'),
      priceSource: _string(json, 'price_source'),
      stock: _optionalNumber(json, 'stock'),
      lots: List.unmodifiable(
        _list(json, 'lots').map((item) => CatalogLot.fromJson(_asObject(item))),
      ),
      components: List.unmodifiable(
        _list(
          json,
          'components',
        ).map((item) => CatalogComponent.fromJson(_asObject(item))),
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'template_name': templateName,
    'sku': sku,
    'price': price,
    'price_source': priceSource,
    'stock': stock,
    'lots': lots.map((lot) => lot.toJson()).toList(),
    'components': components.map((component) => component.toJson()).toList(),
  };
}

class CatalogLot {
  const CatalogLot({
    required this.id,
    required this.lotNumber,
    required this.expiresAt,
    required this.availableQuantity,
  });

  final int id;
  final String? lotNumber;
  final String? expiresAt;
  final double availableQuantity;

  factory CatalogLot.fromJson(Map<String, dynamic> json) => CatalogLot(
    id: _integer(json, 'id'),
    lotNumber: _optionalString(json, 'lot_number'),
    expiresAt: _optionalString(json, 'expires_at'),
    availableQuantity: _number(json, 'available_quantity'),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'lot_number': lotNumber,
    'expires_at': expiresAt,
    'available_quantity': availableQuantity,
  };
}

class CatalogComponent {
  const CatalogComponent({
    required this.variationId,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.variationName,
    required this.sku,
    required this.quantity,
    required this.unitId,
  });

  final int variationId;
  final int productId;
  final String productName;
  final String? productSku;
  final String variationName;
  final String? sku;
  final double quantity;
  final int? unitId;

  factory CatalogComponent.fromJson(Map<String, dynamic> json) {
    final unitId = json['unit_id'];
    if (unitId != null && unitId is! int) {
      throw const FormatException('Catalog component unit ID is invalid.');
    }
    return CatalogComponent(
      variationId: _integer(json, 'variation_id'),
      productId: _integer(json, 'product_id'),
      productName: _string(json, 'product_name'),
      productSku: _optionalString(json, 'product_sku'),
      variationName: _string(json, 'variation_name'),
      sku: _optionalString(json, 'sku'),
      quantity: _number(json, 'quantity'),
      unitId: unitId as int?,
    );
  }

  Map<String, Object?> toJson() => {
    'variation_id': variationId,
    'product_id': productId,
    'product_name': productName,
    'product_sku': productSku,
    'variation_name': variationName,
    'sku': sku,
    'quantity': quantity,
    'unit_id': unitId,
  };
}

class CatalogPromotion {
  const CatalogPromotion({
    required this.id,
    required this.name,
    required this.brandId,
    required this.categoryId,
    required this.variationIds,
    required this.type,
    required this.amount,
    required this.startsAt,
    required this.endsAt,
    required this.priority,
  });

  final int id;
  final String name;
  final int? brandId;
  final int? categoryId;
  final List<int> variationIds;
  final String? type;
  final double amount;
  final DateTime startsAt;
  final DateTime endsAt;
  final int priority;

  factory CatalogPromotion.fromJson(Map<String, dynamic> json) {
    final brandId = json['brand_id'];
    final categoryId = json['category_id'];
    if ((brandId != null && brandId is! int) ||
        (categoryId != null && categoryId is! int)) {
      throw const FormatException('Catalog promotion filters are invalid.');
    }
    return CatalogPromotion(
      id: _integer(json, 'id'),
      name: _string(json, 'name'),
      brandId: brandId as int?,
      categoryId: categoryId as int?,
      variationIds: List.unmodifiable(
        _list(json, 'variation_ids').map((item) {
          if (item is! int || item < 1) {
            throw const FormatException(
              'Catalog promotion variation is invalid.',
            );
          }
          return item;
        }),
      ),
      type: _optionalString(json, 'type'),
      amount: _number(json, 'amount'),
      startsAt: DateTime.parse(_string(json, 'starts_at')),
      endsAt: DateTime.parse(_string(json, 'ends_at')),
      priority: _signedInteger(json, 'priority'),
    );
  }

  bool appliesTo(CatalogProduct product, CatalogVariation variation) {
    if (variationIds.contains(variation.id)) {
      return true;
    }
    if (brandId == null && categoryId == null) {
      return true;
    }
    final brandMatches = brandId == null || brandId == product.brand?.id;
    final categoryMatches =
        categoryId == null ||
        categoryId == product.category?.id ||
        categoryId == product.subCategory?.id;
    return brandMatches && categoryMatches;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'brand_id': brandId,
    'category_id': categoryId,
    'variation_ids': variationIds,
    'type': type,
    'amount': amount,
    'starts_at': startsAt.toIso8601String(),
    'ends_at': endsAt.toIso8601String(),
    'priority': priority,
  };
}

class RecentlySoldProduct {
  const RecentlySoldProduct({
    required this.id,
    required this.name,
    required this.sku,
    required this.imageUrl,
    required this.soldAt,
  });

  final int id;
  final String name;
  final String? sku;
  final String? imageUrl;
  final DateTime soldAt;

  factory RecentlySoldProduct.fromJson(Map<String, dynamic> json) =>
      RecentlySoldProduct(
        id: _integer(json, 'id'),
        name: _string(json, 'name'),
        sku: _optionalString(json, 'sku'),
        imageUrl: _optionalString(json, 'image_url'),
        soldAt: DateTime.parse(_string(json, 'sold_at')),
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'sku': sku,
    'image_url': imageUrl,
    'sold_at': soldAt.toIso8601String(),
  };
}

Map<String, dynamic> _object(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw FormatException('Expected an object for "$key".');
  }
  return Map<String, dynamic>.from(value);
}

Map<String, dynamic> _asObject(Object? value) {
  if (value is! Map) {
    throw const FormatException('Catalog list item is invalid.');
  }
  return Map<String, dynamic>.from(value);
}

List<Object?> _list(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) {
    throw FormatException('Expected a list for "$key".');
  }
  return value.cast<Object?>();
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Expected a non-empty string for "$key".');
  }
  return value;
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is! String) {
    throw FormatException('Expected a string for "$key".');
  }
  return value;
}

bool _boolean(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException('Expected a boolean for "$key".');
  }
  return value;
}

int _integer(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('Expected a non-negative integer for "$key".');
  }
  return value;
}

int _signedInteger(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw FormatException('Expected an integer for "$key".');
  }
  return value;
}

double _number(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num && value.isFinite) {
    return value.toDouble();
  }
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null && parsed.isFinite) {
      return parsed;
    }
  }
  throw FormatException('Expected a numeric value for "$key".');
}

double? _optionalNumber(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is num && value.isFinite) {
    return value.toDouble();
  }
  throw FormatException('Expected a numeric value for "$key".');
}
