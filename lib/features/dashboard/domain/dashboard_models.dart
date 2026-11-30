class DashboardSnapshot {
  const DashboardSnapshot({
    required this.generatedAt,
    required this.businessDate,
    required this.locationId,
    required this.locationName,
    required this.currencyCode,
    required this.currencySymbol,
    required this.salesAmount,
    required this.salesCount,
    required this.soldUnits,
    required this.paymentsReceived,
    required this.paymentsByMethod,
    required this.recentOperations,
    required this.cashRegisterStatus,
    required this.cashRegisterOpenedAt,
    required this.alerts,
  });

  final DateTime generatedAt;
  final String businessDate;
  final int locationId;
  final String locationName;
  final String? currencyCode;
  final String? currencySymbol;
  final double salesAmount;
  final int salesCount;
  final double soldUnits;
  final double paymentsReceived;
  final List<DashboardPayment> paymentsByMethod;
  final List<DashboardOperation> recentOperations;
  final String cashRegisterStatus;
  final DateTime? cashRegisterOpenedAt;
  final List<DashboardAlert> alerts;

  factory DashboardSnapshot.fromJson(Map<String, dynamic> json) {
    final location = _object(json, 'location');
    final currency = _object(json, 'currency');
    final confirmed = _object(json, 'confirmed');
    final cashRegister = _object(json, 'cash_register');
    final payments = _list(confirmed, 'payments_by_method')
        .map((item) => DashboardPayment.fromJson(_asObject(item)))
        .toList(growable: false);
    final operations = _list(confirmed, 'recent_operations')
        .map((item) => DashboardOperation.fromJson(_asObject(item)))
        .toList(growable: false);
    final alerts = _list(json, 'alerts')
        .map((item) => DashboardAlert.fromJson(_asObject(item)))
        .toList(growable: false);
    final openedAt = cashRegister['opened_at'];

    return DashboardSnapshot(
      generatedAt: DateTime.parse(_string(json, 'generated_at')),
      businessDate: _string(json, 'business_date'),
      locationId: _integer(location, 'id'),
      locationName: _string(location, 'name'),
      currencyCode: _optionalString(currency, 'code'),
      currencySymbol: _optionalString(currency, 'symbol'),
      salesAmount: _number(confirmed, 'sales_amount'),
      salesCount: _integer(confirmed, 'sales_count'),
      soldUnits: _number(confirmed, 'sold_units'),
      paymentsReceived: _number(confirmed, 'payments_received'),
      paymentsByMethod: List.unmodifiable(payments),
      recentOperations: List.unmodifiable(operations),
      cashRegisterStatus: _string(cashRegister, 'status'),
      cashRegisterOpenedAt: openedAt == null
          ? null
          : DateTime.parse(_asString(openedAt, 'cash_register.opened_at')),
      alerts: List.unmodifiable(alerts),
    );
  }

  Map<String, Object?> toJson() => {
    'generated_at': generatedAt.toIso8601String(),
    'business_date': businessDate,
    'location': {'id': locationId, 'name': locationName},
    'currency': {'code': currencyCode, 'symbol': currencySymbol},
    'confirmed': {
      'sales_amount': salesAmount,
      'sales_count': salesCount,
      'sold_units': soldUnits,
      'payments_received': paymentsReceived,
      'payments_by_method': paymentsByMethod
          .map((payment) => payment.toJson())
          .toList(),
      'recent_operations': recentOperations
          .map((operation) => operation.toJson())
          .toList(),
    },
    'cash_register': {
      'status': cashRegisterStatus,
      'opened_at': cashRegisterOpenedAt?.toIso8601String(),
    },
    'alerts': alerts.map((alert) => alert.toJson()).toList(),
  };
}

class DashboardPayment {
  const DashboardPayment({required this.method, required this.amount});

  final String method;
  final double amount;

  factory DashboardPayment.fromJson(Map<String, dynamic> json) =>
      DashboardPayment(
        method: _string(json, 'method'),
        amount: _number(json, 'amount'),
      );

  Map<String, Object> toJson() => {'method': method, 'amount': amount};
}

class DashboardOperation {
  const DashboardOperation({
    required this.id,
    required this.reference,
    required this.occurredAt,
    required this.amount,
    required this.paymentStatus,
  });

  final int id;
  final String reference;
  final DateTime occurredAt;
  final double amount;
  final String paymentStatus;

  factory DashboardOperation.fromJson(Map<String, dynamic> json) =>
      DashboardOperation(
        id: _integer(json, 'id'),
        reference: _string(json, 'reference'),
        occurredAt: DateTime.parse(_string(json, 'occurred_at')),
        amount: _number(json, 'amount'),
        paymentStatus: _string(json, 'payment_status'),
      );

  Map<String, Object> toJson() => {
    'id': id,
    'reference': reference,
    'occurred_at': occurredAt.toIso8601String(),
    'amount': amount,
    'payment_status': paymentStatus,
  };
}

class DashboardAlert {
  const DashboardAlert({required this.code, this.count});

  final String code;
  final int? count;

  factory DashboardAlert.fromJson(Map<String, dynamic> json) {
    final count = json['count'];
    if (count != null && count is! int) {
      throw const FormatException('Dashboard alert count is invalid.');
    }
    return DashboardAlert(code: _string(json, 'code'), count: count as int?);
  }

  Map<String, Object?> toJson() => {'code': code, 'count': count};
}

Map<String, dynamic> _object(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw FormatException('Expected an object for "$key".');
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

Map<String, dynamic> _asObject(Object? value) {
  if (value is! Map) {
    throw const FormatException('Dashboard list item is invalid.');
  }
  return Map<String, dynamic>.from(value);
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

String _asString(Object value, String key) {
  if (value is! String) {
    throw FormatException('Expected a string for "$key".');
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
