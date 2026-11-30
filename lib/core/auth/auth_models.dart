class AuthLocation {
  const AuthLocation({
    required this.id,
    required this.name,
    this.code,
    this.address,
    this.phone,
    this.email,
  });

  final int id;
  final String name;
  final String? code;
  final String? address;
  final String? phone;
  final String? email;

  factory AuthLocation.fromJson(Map<String, dynamic> json) => AuthLocation(
    id: _requiredInt(json, 'id'),
    name: _requiredString(json, 'name'),
    code: _optionalString(json, 'code'),
    address: _optionalString(json, 'address'),
    phone: _optionalString(json, 'phone'),
    email: _optionalString(json, 'email'),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'code': code,
    'address': address,
    'phone': phone,
    'email': email,
  };
}

class AuthSession {
  const AuthSession({
    required this.serverUrl,
    required this.sessionId,
    required this.deviceId,
    required this.deviceUuid,
    required this.deviceName,
    required this.devicePlatform,
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
    required this.lastValidatedAt,
    required this.lastValidatedLocalAt,
    required this.offlineGraceDays,
    required this.userId,
    required this.username,
    required this.fullName,
    this.userEmail,
    this.userPhone,
    required this.businessId,
    required this.businessName,
    this.businessTimeZone,
    this.businessCurrencyName,
    this.businessCurrencyCode,
    this.businessCurrencySymbol,
    required this.subscriptionActive,
    required this.subscriptionExpiresAt,
    required this.permissions,
    required this.locations,
    required this.canManageBusinessDevices,
  });

  final String serverUrl;
  final String sessionId;
  final int deviceId;
  final String deviceUuid;
  final String deviceName;
  final String devicePlatform;
  final String accessToken;
  final String refreshToken;
  final DateTime accessExpiresAt;
  final DateTime refreshExpiresAt;
  final DateTime lastValidatedAt;
  final DateTime lastValidatedLocalAt;
  final int offlineGraceDays;
  final int userId;
  final String username;
  final String fullName;
  final String? userEmail;
  final String? userPhone;
  final int businessId;
  final String businessName;
  final String? businessTimeZone;
  final String? businessCurrencyName;
  final String? businessCurrencyCode;
  final String? businessCurrencySymbol;
  final bool subscriptionActive;
  final DateTime? subscriptionExpiresAt;
  final List<String> permissions;
  final List<AuthLocation> locations;
  final bool canManageBusinessDevices;

  factory AuthSession.fromServerJson(
    Map<String, dynamic> json, {
    required String serverUrl,
    required DateTime receivedAt,
    AuthSession? previous,
    String? deviceUuid,
    String? fallbackAccessToken,
    String? fallbackRefreshToken,
  }) {
    final device = _requiredObject(json, 'device');
    final user = _requiredObject(json, 'user');
    final business = _requiredObject(json, 'business');
    final subscription = _requiredObject(json, 'subscription');
    final currency = business['currency'] is Map
        ? Map<String, dynamic>.from(business['currency'] as Map)
        : null;
    final token =
        _optionalString(json, 'access_token') ??
        previous?.accessToken ??
        fallbackAccessToken;
    final refresh =
        _optionalString(json, 'refresh_token') ??
        previous?.refreshToken ??
        fallbackRefreshToken;
    final locationsJson = json['locations'];
    final permissionsJson = json['permissions'];

    if (token == null || refresh == null) {
      throw const FormatException('Authentication tokens are missing.');
    }
    if (locationsJson is! List || permissionsJson is! List) {
      throw const FormatException('Authentication permissions are invalid.');
    }
    if (!permissionsJson.every((permission) => permission is String)) {
      throw const FormatException('Authentication permissions are invalid.');
    }
    if (!locationsJson.every((location) => location is Map)) {
      throw const FormatException('Authentication locations are invalid.');
    }

    final subscriptionActive = subscription['active'];
    if (subscriptionActive is! bool) {
      throw const FormatException('Authentication subscription is invalid.');
    }

    final expiryValue = subscription['expires_at'];
    final serverTime = DateTime.parse(_requiredString(json, 'server_time'));
    final resolvedUuid =
        _optionalString(device, 'uuid') ?? deviceUuid ?? previous?.deviceUuid;
    if (resolvedUuid == null) {
      throw const FormatException(
        'Authentication device identifier is missing.',
      );
    }

    return AuthSession(
      serverUrl: serverUrl,
      sessionId: _requiredString(json, 'session_id'),
      deviceId: _requiredInt(device, 'id'),
      deviceUuid: resolvedUuid,
      deviceName: _requiredString(device, 'name'),
      devicePlatform: _requiredString(device, 'platform'),
      accessToken: token,
      refreshToken: refresh,
      accessExpiresAt: DateTime.parse(
        _requiredString(json, 'access_expires_at'),
      ),
      refreshExpiresAt: DateTime.parse(
        _requiredString(json, 'refresh_expires_at'),
      ),
      lastValidatedAt: serverTime,
      lastValidatedLocalAt: receivedAt,
      offlineGraceDays: _requiredInt(json, 'offline_grace_days'),
      userId: _requiredInt(user, 'id'),
      username: _requiredString(user, 'username'),
      fullName: _requiredString(user, 'full_name'),
      userEmail: _optionalString(user, 'email'),
      userPhone: _optionalString(user, 'phone'),
      businessId: _requiredInt(business, 'id'),
      businessName: _requiredString(business, 'name'),
      businessTimeZone: _optionalString(business, 'time_zone'),
      businessCurrencyName: currency == null
          ? null
          : _optionalString(currency, 'name'),
      businessCurrencyCode: currency == null
          ? null
          : _optionalString(currency, 'code'),
      businessCurrencySymbol: currency == null
          ? null
          : _optionalString(currency, 'symbol'),
      subscriptionActive: subscriptionActive,
      subscriptionExpiresAt: expiryValue == null
          ? null
          : DateTime.parse(
              _expectString(expiryValue, 'subscription.expires_at'),
            ),
      permissions: List<String>.unmodifiable(permissionsJson.cast<String>()),
      locations: List<AuthLocation>.unmodifiable(
        locationsJson.map(
          (location) =>
              AuthLocation.fromJson(Map<String, dynamic>.from(location as Map)),
        ),
      ),
      canManageBusinessDevices: _requiredBool(
        json,
        'can_manage_business_devices',
      ),
    );
  }

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Unsupported authentication session schema.');
    }

    final saved = _requiredObject(json, 'serverData');
    return AuthSession.fromServerJson(
      saved,
      serverUrl: _requiredString(json, 'serverUrl'),
      receivedAt: DateTime.parse(_requiredString(json, 'lastValidatedLocalAt')),
      deviceUuid: _requiredString(json, 'deviceUuid'),
      fallbackAccessToken: _requiredString(json, 'accessToken'),
      fallbackRefreshToken: _requiredString(json, 'refreshToken'),
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'serverUrl': serverUrl,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'deviceUuid': deviceUuid,
    'lastValidatedLocalAt': lastValidatedLocalAt.toIso8601String(),
    'serverData': {
      'session_id': sessionId,
      'device': {
        'id': deviceId,
        'uuid': deviceUuid,
        'name': deviceName,
        'platform': devicePlatform,
      },
      'access_expires_at': accessExpiresAt.toIso8601String(),
      'refresh_expires_at': refreshExpiresAt.toIso8601String(),
      'offline_grace_days': offlineGraceDays,
      'server_time': lastValidatedAt.toIso8601String(),
      'user': {
        'id': userId,
        'username': username,
        'full_name': fullName,
        'email': userEmail,
        'phone': userPhone,
      },
      'business': {
        'id': businessId,
        'name': businessName,
        'time_zone': businessTimeZone,
        'currency': {
          'name': businessCurrencyName,
          'code': businessCurrencyCode,
          'symbol': businessCurrencySymbol,
        },
      },
      'subscription': {
        'active': subscriptionActive,
        'expires_at': subscriptionExpiresAt?.toIso8601String(),
      },
      'permissions': permissions,
      'locations': locations.map((location) => location.toJson()).toList(),
      'can_manage_business_devices': canManageBusinessDevices,
    },
  };
}

class AuthorizedDevice {
  const AuthorizedDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.user,
    required this.lastSeenAt,
    required this.revokedAt,
    required this.sessionExpiresAt,
    required this.isCurrent,
    required this.canRevoke,
  });

  final int id;
  final String name;
  final String platform;
  final String user;
  final DateTime? lastSeenAt;
  final DateTime? revokedAt;
  final DateTime? sessionExpiresAt;
  final bool isCurrent;
  final bool canRevoke;

  factory AuthorizedDevice.fromJson(Map<String, dynamic> json) {
    return AuthorizedDevice(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      platform: _requiredString(json, 'platform'),
      user: _requiredString(json, 'user'),
      lastSeenAt: _optionalDate(json, 'last_seen_at'),
      revokedAt: _optionalDate(json, 'revoked_at'),
      sessionExpiresAt: _optionalDate(json, 'session_expires_at'),
      isCurrent: _requiredBool(json, 'is_current'),
      canRevoke: _requiredBool(json, 'can_revoke'),
    );
  }
}

String _requiredString(Map<String, dynamic> json, String key) {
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
  return _expectString(value, key);
}

String _expectString(Object value, String key) {
  if (value is! String) {
    throw FormatException('Expected a string for "$key".');
  }
  return value;
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('Expected a non-negative integer for "$key".');
  }
  return value;
}

bool _requiredBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException('Expected a boolean for "$key".');
  }
  return value;
}

DateTime? _optionalDate(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  return DateTime.parse(_expectString(value, key));
}

Map<String, dynamic> _requiredObject(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw FormatException('Expected an object for "$key".');
  }
  return Map<String, dynamic>.from(value);
}
