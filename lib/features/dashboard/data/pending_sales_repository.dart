import 'dart:convert';

import '../../../app/app_settings_controller.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_secure_storage.dart';
import '../domain/dashboard_models.dart';

class PendingSaleRecord {
  const PendingSaleRecord({
    required this.id,
    required this.userId,
    required this.businessId,
    required this.locationId,
    required this.createdAt,
    required this.amount,
    required this.productUnits,
    required this.currencyCode,
    required this.payload,
    this.syncError,
  });

  final String id;
  final int userId;
  final int businessId;
  final int locationId;
  final DateTime createdAt;
  final double amount;
  final double productUnits;
  final String currencyCode;
  final Map<String, Object?> payload;
  final String? syncError;

  factory PendingSaleRecord.fromJson(Map<String, dynamic> json) {
    final payload = json['payload'];
    if (payload is! Map) {
      throw const FormatException('Pending sale payload is invalid.');
    }
    return PendingSaleRecord(
      id: _requiredString(json, 'id'),
      userId: _requiredInt(json, 'user_id'),
      businessId: _requiredInt(json, 'business_id'),
      locationId: _requiredInt(json, 'location_id'),
      createdAt: DateTime.parse(_requiredString(json, 'created_at')),
      amount: _requiredNumber(json, 'amount'),
      productUnits: _requiredNumber(json, 'product_units'),
      currencyCode: _requiredString(json, 'currency_code'),
      payload: Map<String, Object?>.from(payload),
      syncError: json['sync_error'] is String
          ? json['sync_error'] as String
          : null,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'user_id': userId,
    'business_id': businessId,
    'location_id': locationId,
    'created_at': createdAt.toIso8601String(),
    'amount': amount,
    'product_units': productUnits,
    'currency_code': currencyCode,
    'payload': payload,
    'sync_error': syncError,
  };
}

class LocalDashboardSummary {
  const LocalDashboardSummary({
    required this.pendingSales,
    required this.pendingAmount,
    required this.pendingProductUnits,
    required this.todaySales,
    required this.todayAmount,
    required this.todayProductUnits,
  });

  final List<PendingSaleRecord> pendingSales;
  final double pendingAmount;
  final double pendingProductUnits;
  final int todaySales;
  final double todayAmount;
  final double todayProductUnits;

  int get pendingCount => pendingSales.length;
}

class DashboardSnapshotCache {
  const DashboardSnapshotCache({
    required this.snapshot,
    required this.lastSyncedAt,
  });

  final DashboardSnapshot snapshot;
  final DateTime lastSyncedAt;
}

class PendingSalesRepository implements LocalBusinessDataResetCoordinator {
  PendingSalesRepository({required this.storage, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const _pendingSalePrefix = 'mytmpos.pending_sales.';
  static const _dashboardCacheKey = 'mytmpos.dashboard.cache.v1';

  final AuthSecretStorage storage;
  final DateTime Function() _clock;

  Future<List<PendingSaleRecord>> loadPendingSales() async {
    final all = await storage.readAll();
    final records = <PendingSaleRecord>[];
    for (final entry in all.entries.where(
      (entry) => entry.key.startsWith(_pendingSalePrefix),
    )) {
      try {
        final decoded = jsonDecode(entry.value);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Pending sale record is invalid.');
        }
        records.add(PendingSaleRecord.fromJson(decoded));
      } on FormatException catch (error) {
        throw AuthSessionStorageException(
          'Une vente locale en attente est illisible.',
          cause: error,
        );
      }
    }
    records.sort((left, right) => right.createdAt.compareTo(left.createdAt));
    return List.unmodifiable(records);
  }

  Future<void> enqueue(PendingSaleRecord sale) async {
    if (sale.id.isEmpty ||
        sale.userId < 1 ||
        sale.businessId < 1 ||
        sale.locationId < 1 ||
        !sale.amount.isFinite ||
        sale.amount < 0 ||
        !sale.productUnits.isFinite ||
        sale.productUnits < 0 ||
        sale.currencyCode.isEmpty) {
      throw const FormatException('Pending sale data is invalid.');
    }
    final key = '$_pendingSalePrefix${sale.id}';
    if (await storage.read(key) != null) {
      throw StateError('A pending sale with this identifier already exists.');
    }
    await storage.write(key, jsonEncode(sale.toJson()));
  }

  Future<void> update(PendingSaleRecord sale) async {
    if (sale.id.isEmpty) {
      throw const FormatException('Pending sale identifier is required.');
    }
    final key = '$_pendingSalePrefix${sale.id}';
    if (await storage.read(key) == null) {
      throw StateError('The pending sale does not exist.');
    }
    await storage.write(key, jsonEncode(sale.toJson()));
  }

  Future<void> markSynchronized(String saleId) async {
    if (saleId.isEmpty) {
      throw const FormatException('Pending sale identifier is required.');
    }
    await storage.delete('$_pendingSalePrefix$saleId');
  }

  Future<LocalDashboardSummary> summarize(
    AuthSession session,
    int locationId,
  ) async {
    final now = _clock().toLocal();
    final records = (await loadPendingSales())
        .where(
          (sale) =>
              sale.userId == session.userId &&
              sale.businessId == session.businessId &&
              sale.locationId == locationId,
        )
        .toList(growable: false);
    final todays = records.where((sale) {
      final date = sale.createdAt.toLocal();
      return date.year == now.year &&
          date.month == now.month &&
          date.day == now.day;
    });

    return LocalDashboardSummary(
      pendingSales: records,
      pendingAmount: records.fold(0, (total, sale) => total + sale.amount),
      pendingProductUnits: records.fold(
        0,
        (total, sale) => total + sale.productUnits,
      ),
      todaySales: todays.length,
      todayAmount: todays.fold(0, (total, sale) => total + sale.amount),
      todayProductUnits: todays.fold(
        0,
        (total, sale) => total + sale.productUnits,
      ),
    );
  }

  Future<void> saveSnapshot(
    AuthSession session,
    int locationId,
    DashboardSnapshot snapshot,
    DateTime lastSyncedAt,
  ) async {
    if (snapshot.locationId != locationId) {
      throw const FormatException(
        'Dashboard snapshot does not match the selected location.',
      );
    }
    await storage.write(
      _dashboardCacheKey,
      jsonEncode({
        'server_url': session.serverUrl,
        'user_id': session.userId,
        'business_id': session.businessId,
        'location_id': locationId,
        'last_synced_at': lastSyncedAt.toIso8601String(),
        'snapshot': snapshot.toJson(),
      }),
    );
  }

  Future<DashboardSnapshotCache?> loadSnapshot(
    AuthSession session,
    int locationId,
  ) async {
    final raw = await storage.read(_dashboardCacheKey);
    if (raw == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['server_url'] is! String ||
          decoded['user_id'] is! int ||
          decoded['business_id'] is! int ||
          decoded['location_id'] is! int ||
          decoded['last_synced_at'] is! String ||
          decoded['snapshot'] is! Map) {
        throw const FormatException('Saved dashboard snapshot is invalid.');
      }

      if (decoded['server_url'] != session.serverUrl ||
          decoded['user_id'] != session.userId ||
          decoded['business_id'] != session.businessId ||
          decoded['location_id'] != locationId) {
        return null;
      }

      final snapshot = DashboardSnapshot.fromJson(
        Map<String, dynamic>.from(decoded['snapshot'] as Map),
      );
      if (snapshot.locationId != locationId) {
        throw const FormatException(
          'Saved dashboard snapshot has a different location.',
        );
      }

      return DashboardSnapshotCache(
        snapshot: snapshot,
        lastSyncedAt: DateTime.parse(decoded['last_synced_at'] as String),
      );
    } on FormatException catch (error) {
      throw AuthSessionStorageException(
        'Le dernier tableau de bord enregistré est invalide.',
        cause: error,
      );
    }
  }

  @override
  Future<bool> hasUnsynchronizedOperations() async =>
      (await loadPendingSales()).isNotEmpty;

  @override
  Future<void> clearLocalBusinessData() async {
    final all = await storage.readAll();
    for (final key in all.keys.where(
      (key) =>
          key.startsWith(_pendingSalePrefix) ||
          key.startsWith('mytmpos.catalog.') ||
          key == _dashboardCacheKey,
    )) {
      await storage.delete(key);
    }
  }
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Expected a non-empty string for "$key".');
  }
  return value;
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 1) {
    throw FormatException('Expected a positive integer for "$key".');
  }
  return value;
}

double _requiredNumber(Map<String, dynamic> json, String key) {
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
