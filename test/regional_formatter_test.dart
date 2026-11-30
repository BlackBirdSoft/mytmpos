import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/config/app_settings.dart';
import 'package:mytmpos/core/formatting/regional_formatter.dart';

void main() {
  test('formats XAF using the configured thousands separator', () {
    const formatter = RegionalFormatter(AppSettings());

    expect(formatter.formatCurrency(1234567.8), '1 234 568 XAF');
    expect(formatter.formatDate(DateTime(2026, 1, 2)), '02/01/2026');
  });

  test('uses the selected decimal and thousands separators', () {
    const formatter = RegionalFormatter(
      AppSettings(
        currencyCode: 'EUR',
        decimalSeparator: '.',
        thousandsSeparator: ',',
      ),
    );

    expect(formatter.formatCurrency(1234567.5), '1,234,567.50 EUR');
  });
}
