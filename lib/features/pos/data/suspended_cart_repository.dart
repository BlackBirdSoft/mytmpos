import 'dart:convert';

import '../../../app/app_settings_controller.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';

class SuspendedCartRecord {
  const SuspendedCartRecord({
    required this.id,
    required this.userId,
    required this.businessId,
    required this.locationId,
    required this.createdAt,
    required this.updatedAt,
    required this.productUnits,
    required this.estimatedTotal,
    required this.payload,
  });

  final String id;
  final int userId;
  final int businessId;
  final int locationId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double productUnits;
  final double estimatedTotal;
  final Map<String, Object?> payload;

  factory SuspendedCartRecord.fromJson(Map<String, dynamic> json) {
    final payload = json['payload'];
    final productUnits = json['product_units'];
    final estimatedTotal = json['estimated_total'];
    if (payload is! Map ||
        productUnits is! num ||
        !productUnits.isFinite ||
        productUnits < 0 ||
        estimatedTotal is! num ||
        !estimatedTotal.isFinite ||
        estimatedTotal < 0) {
      throw const FormatException(
        'Les données du panier suspendu sont invalides.',
      );
    }

    return SuspendedCartRecord(
      id: _string(json, 'id'),
      userId: _positiveInteger(json, 'user_id'),
      businessId: _positiveInteger(json, 'business_id'),
      locationId: _positiveInteger(json, 'location_id'),
      createdAt: DateTime.parse(_string(json, 'created_at')),
      updatedAt: DateTime.parse(_string(json, 'updated_at')),
      productUnits: productUnits.toDouble(),
      estimatedTotal: estimatedTotal.toDouble(),
      payload: Map<String, Object?>.from(payload),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'user_id': userId,
    'business_id': businessId,
    'location_id': locationId,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'product_units': productUnits,
    'estimated_total': estimatedTotal,
    'payload': payload,
  };
}

class SuspendedCartRepository implements LocalBusinessDataResetCoordinator {
  SuspendedCartRepository({required this.storage});

  static const _prefix = 'mytmpos.suspended_cart.';
  final AuthSecretStorage storage;

  Future<List<SuspendedCartRecord>> loadForScope(
    AuthSession session,
    int locationId,
  ) async {
    final records = <SuspendedCartRecord>[];
    final values = await storage.readAll();
    for (final entry in values.entries.where(
      (entry) => entry.key.startsWith(_prefix),
    )) {
      try {
        final decoded = jsonDecode(entry.value);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Le panier suspendu est invalide.');
        }
        final record = SuspendedCartRecord.fromJson(decoded);
        if (record.userId == session.userId &&
            record.businessId == session.businessId &&
            record.locationId == locationId) {
          records.add(record);
        }
      } on FormatException catch (error) {
        throw AuthSessionStorageException(
          'Un panier suspendu ne peut pas être lu.',
          cause: error,
        );
      }
    }
    records.sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    return List.unmodifiable(records);
  }

  Future<void> save(SuspendedCartRecord record) async {
    if (record.id.isEmpty ||
        record.userId < 1 ||
        record.businessId < 1 ||
        record.locationId < 1 ||
        !record.productUnits.isFinite ||
        record.productUnits < 0 ||
        !record.estimatedTotal.isFinite ||
        record.estimatedTotal < 0) {
      throw const FormatException(
        'Les données du panier suspendu sont invalides.',
      );
    }
    await storage.write('$_prefix${record.id}', jsonEncode(record.toJson()));
  }

  Future<void> delete(String id) async {
    if (id.isEmpty) {
      throw const FormatException('L’identifiant du panier est obligatoire.');
    }
    await storage.delete('$_prefix$id');
  }

  @override
  Future<bool> hasUnsynchronizedOperations() async => false;

  @override
  Future<void> clearLocalBusinessData() async {
    final all = await storage.readAll();
    for (final key in all.keys.where((key) => key.startsWith(_prefix))) {
      await storage.delete(key);
    }
  }
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('La valeur "$key" du panier est invalide.');
  }
  return value;
}

int _positiveInteger(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 1) {
    throw FormatException('La valeur "$key" du panier est invalide.');
  }
  return value;
}
