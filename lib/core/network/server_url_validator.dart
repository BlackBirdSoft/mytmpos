import 'dart:io';

class ServerUrlValidator {
  const ServerUrlValidator._();

  static Uri? parse(String input) {
    final value = input.trim();
    if (value.isEmpty || value.contains(RegExp(r'\s'))) {
      return null;
    }

    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        !['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }

    final host = uri.host;
    final isNumericIpv4 = RegExp(r'^\d+(?:\.\d+){3}$').hasMatch(host);
    if (isNumericIpv4 && InternetAddress.tryParse(host) == null) {
      return null;
    }
    if (InternetAddress.tryParse(host) == null &&
        host != 'localhost' &&
        !_isValidDomain(host)) {
      return null;
    }

    try {
      if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
        return null;
      }
    } on FormatException {
      return null;
    }

    final normalizedPath = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return uri.replace(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host.toLowerCase(),
      path: normalizedPath,
    );
  }

  static bool _isValidDomain(String host) {
    if (host.length > 253 || host.startsWith('.') || host.endsWith('.')) {
      return false;
    }

    final labels = host.split('.');
    return labels.length >= 2 &&
        labels.every(
          (label) =>
              label.length <= 63 &&
              RegExp(r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?$')
                  .hasMatch(label),
        );
  }
}
