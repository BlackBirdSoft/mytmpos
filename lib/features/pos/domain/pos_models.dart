class PosConfiguration {
  const PosConfiguration({
    required this.locationName,
    required this.currencyCode,
    required this.currencySymbol,
    required this.customers,
    required this.defaultCustomerId,
    required this.taxes,
    required this.paymentMethods,
    required this.canEditPrice,
    required this.canEditDiscount,
    required this.canCloseRegister,
    required this.registerOpen,
    required this.registerId,
    required this.requiresSingleRegister,
    required this.subscriptionActive,
  });

  final String locationName;
  final String currencyCode;
  final String currencySymbol;
  final List<PosCustomer> customers;
  final int? defaultCustomerId;
  final List<PosTax> taxes;
  final List<PosPaymentMethod> paymentMethods;
  final bool canEditPrice;
  final bool canEditDiscount;
  final bool canCloseRegister;
  final bool registerOpen;
  final int? registerId;
  final bool requiresSingleRegister;
  final bool subscriptionActive;

  factory PosConfiguration.fromJson(Map<String, dynamic> json) {
    final location = _object(json, 'location');
    final currency = _object(json, 'currency');
    final permissions = _object(json, 'permissions');
    final cashRegister = _object(json, 'cash_register');
    final registerId = cashRegister['id'];
    final canCloseRegister = permissions['close_register'];
    if (canCloseRegister != null && canCloseRegister is! bool) {
      throw const FormatException('La permission de caisse est invalide.');
    }
    if (registerId != null && registerId is! int) {
      throw const FormatException('La session de caisse est invalide.');
    }
    final defaultCustomerId = json['default_customer_id'];
    if (defaultCustomerId != null && defaultCustomerId is! int) {
      throw const FormatException('Le client par défaut est invalide.');
    }

    return PosConfiguration(
      locationName: _string(location, 'name'),
      currencyCode: _optionalString(currency, 'code') ?? '',
      currencySymbol: _optionalString(currency, 'symbol') ?? '',
      customers: List.unmodifiable(
        _list(
          json,
          'customers',
        ).map((item) => PosCustomer.fromJson(_asObject(item))),
      ),
      defaultCustomerId: defaultCustomerId as int?,
      taxes: List.unmodifiable(
        _list(json, 'taxes').map((item) => PosTax.fromJson(_asObject(item))),
      ),
      paymentMethods: List.unmodifiable(
        _list(
          json,
          'payment_methods',
        ).map((item) => PosPaymentMethod.fromJson(_asObject(item))),
      ),
      canEditPrice: _boolean(permissions, 'edit_price'),
      canEditDiscount: _boolean(permissions, 'edit_discount'),
      canCloseRegister: canCloseRegister == true,
      registerOpen: _string(cashRegister, 'status') == 'open',
      registerId: registerId as int?,
      requiresSingleRegister: _boolean(
        cashRegister,
        'requires_single_register',
      ),
      subscriptionActive: _boolean(json, 'subscription_active'),
    );
  }
}

class PosCustomer {
  const PosCustomer({
    required this.id,
    required this.name,
    required this.reference,
    required this.isDefault,
  });

  final int id;
  final String name;
  final String? reference;
  final bool isDefault;

  factory PosCustomer.fromJson(Map<String, dynamic> json) => PosCustomer(
    id: _integer(json, 'id'),
    name: _string(json, 'name'),
    reference: _optionalString(json, 'reference'),
    isDefault: _boolean(json, 'is_default'),
  );
}

class PosTax {
  const PosTax({required this.id, required this.name, required this.amount});

  final int id;
  final String name;
  final double amount;

  factory PosTax.fromJson(Map<String, dynamic> json) => PosTax(
    id: _integer(json, 'id'),
    name: _string(json, 'name'),
    amount: _number(json, 'amount'),
  );
}

class PosPaymentMethod {
  const PosPaymentMethod({required this.code, required this.name});

  final String code;
  final String name;

  factory PosPaymentMethod.fromJson(Map<String, dynamic> json) =>
      PosPaymentMethod(
        code: _string(json, 'code'),
        name: _string(json, 'name'),
      );
}

class PosQuote {
  const PosQuote({
    required this.customerName,
    required this.items,
    required this.subtotal,
    required this.lineTax,
    required this.discount,
    required this.tax,
    required this.shipping,
    required this.additionalCharges,
    required this.total,
    required this.currencyCode,
    required this.currencySymbol,
  });

  final String customerName;
  final List<PosQuoteItem> items;
  final double subtotal;
  final double lineTax;
  final double discount;
  final double tax;
  final double shipping;
  final double additionalCharges;
  final double total;
  final String currencyCode;
  final String currencySymbol;

  double get subtotalExTax =>
      items.fold(0, (total, item) => total + item.subtotalExTax);

  factory PosQuote.fromJson(Map<String, dynamic> json) {
    final totals = _object(json, 'totals');
    final currency = _object(json, 'currency');
    final customer = json['customer'];

    return PosQuote(
      customerName: customer is Map
          ? _string(Map<String, dynamic>.from(customer), 'name')
          : '',
      items: List.unmodifiable(
        _list(
          json,
          'items',
        ).map((item) => PosQuoteItem.fromJson(_asObject(item))),
      ),
      subtotal: _number(totals, 'subtotal'),
      lineTax: _number(totals, 'line_tax'),
      discount: _number(totals, 'discount'),
      tax: _number(totals, 'tax'),
      shipping: _number(totals, 'shipping'),
      additionalCharges: _number(totals, 'additional_charges'),
      total: _number(totals, 'final_total'),
      currencyCode: _optionalString(currency, 'code') ?? '',
      currencySymbol: _optionalString(currency, 'symbol') ?? '',
    );
  }
}

class PosQuoteItem {
  const PosQuoteItem({
    required this.variationId,
    required this.name,
    required this.sku,
    required this.quantity,
    required this.unitPrice,
    required this.unitPriceIncludingTax,
    required this.discountType,
    required this.discountAmount,
    required this.lotId,
    required this.serialNumbers,
    required this.subtotalExTax,
    required this.tax,
    required this.total,
  });

  final int variationId;
  final String name;
  final String? sku;
  final double quantity;
  final double unitPrice;
  final double unitPriceIncludingTax;
  final String? discountType;
  final double discountAmount;
  final int? lotId;
  final List<String> serialNumbers;
  final double subtotalExTax;
  final double tax;
  final double total;

  factory PosQuoteItem.fromJson(Map<String, dynamic> json) {
    final lotId = json['lot_no_line_id'];
    if (lotId != null && (lotId is! int || lotId < 1)) {
      throw const FormatException('Le lot de la ligne POS est invalide.');
    }
    final serialNumbers = json['serial_numbers'] ?? const [];
    if (serialNumbers is! List ||
        !serialNumbers.every((serial) => serial is String)) {
      throw const FormatException(
        'Les numéros de série de la ligne POS sont invalides.',
      );
    }
    return PosQuoteItem(
      variationId: _integer(json, 'variation_id'),
      name: _string(json, 'name'),
      sku: _optionalString(json, 'sku'),
      quantity: _number(json, 'quantity'),
      unitPrice: _number(json, 'unit_price'),
      unitPriceIncludingTax: _number(json, 'unit_price_inc_tax'),
      discountType: _optionalString(json, 'line_discount_type'),
      discountAmount: _number(json, 'line_discount_amount'),
      lotId: lotId as int?,
      serialNumbers: List.unmodifiable(serialNumbers.cast<String>()),
      subtotalExTax: _number(json, 'subtotal_ex_tax'),
      tax: _number(json, 'tax'),
      total: _number(json, 'total'),
    );
  }
}

class PosReceipt {
  const PosReceipt({
    required this.id,
    required this.reference,
    required this.occurredAt,
    required this.customerName,
    required this.quote,
    required this.paid,
    required this.due,
    required this.paymentStatus,
  });

  final int id;
  final String reference;
  final DateTime occurredAt;
  final String customerName;
  final PosQuote quote;
  final double paid;
  final double due;
  final String paymentStatus;

  factory PosReceipt.fromJson(Map<String, dynamic> json) {
    final customer = _object(json, 'customer');
    final occurredAt = DateTime.tryParse(_string(json, 'occurred_at'));
    if (occurredAt == null) {
      throw const FormatException('La date du reçu est invalide.');
    }
    return PosReceipt(
      id: _integer(json, 'id'),
      reference: _string(json, 'reference'),
      occurredAt: occurredAt,
      customerName: _string(customer, 'name'),
      quote: PosQuote.fromJson(json),
      paid: _number(json, 'paid'),
      due: _number(json, 'due'),
      paymentStatus: _string(json, 'payment_status'),
    );
  }
}

Map<String, dynamic> _object(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw FormatException('La réponse POS ne contient pas "$key".');
  }
  return Map<String, dynamic>.from(value);
}

List<dynamic> _list(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) {
    throw FormatException('La réponse POS ne contient pas "$key".');
  }
  return value;
}

Map<String, dynamic> _asObject(Object? value) {
  if (value is! Map) {
    throw const FormatException('Un élément de la réponse POS est invalide.');
  }
  return Map<String, dynamic>.from(value);
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('La valeur POS "$key" est invalide.');
  }
  return value;
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is! String) {
    throw FormatException('La valeur POS "$key" est invalide.');
  }
  return value;
}

int _integer(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('La valeur POS "$key" est invalide.');
  }
  return value;
}

double _number(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num && value.isFinite) {
    return value.toDouble();
  }
  throw FormatException('La valeur POS "$key" est invalide.');
}

bool _boolean(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException('La valeur POS "$key" est invalide.');
  }
  return value;
}
