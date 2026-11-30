import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/network/server_url_validator.dart';

void main() {
  group('ServerUrlValidator', () {
    test('accepts supported public, local, and IP server addresses', () {
      for (final value in [
        'https://mondomaine.com',
        'https://boutique.ticketmarchand.com',
        'http://ticketmarchand.test:8088',
        'http://192.168.1.10:8088',
        'http://[::1]:8080',
      ]) {
        expect(ServerUrlValidator.parse(value), isNotNull, reason: value);
      }
    });

    test('normalizes whitespace around an address and trailing slash', () {
      expect(
        ServerUrlValidator.parse('  HTTPS://TicketMarchand.test/  ').toString(),
        'https://ticketmarchand.test',
      );
    });

    test('rejects unsupported, ambiguous, and invalid addresses', () {
      for (final value in [
        '',
        'ticketmarchand.test',
        'ftp://ticketmarchand.test',
        'https://',
        'http://user:password@example.com',
        'http://example.com:0',
        'http://example.com:70000',
        'http://999.999.999.999',
        'http://example.com/path?token=secret',
      ]) {
        expect(ServerUrlValidator.parse(value), isNull, reason: value);
      }
    });
  });
}
