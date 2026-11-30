import '../network/server_url_validator.dart';

class AppSettings {
  const AppSettings({
    this.serverUrl,
    this.languageCode = 'fr',
    this.currencyCode = 'XAF',
    this.datePattern = 'dd/MM/yyyy',
    this.decimalSeparator = ',',
    this.thousandsSeparator = ' ',
  });

  static const supportedCurrencies = ['XAF', 'EUR', 'USD'];
  static const supportedDatePatterns = [
    'dd/MM/yyyy',
    'yyyy-MM-dd',
    'MM/dd/yyyy',
  ];
  static const supportedSeparators = [',', '.', ' '];

  final String? serverUrl;
  final String languageCode;
  final String currencyCode;
  final String datePattern;
  final String decimalSeparator;
  final String thousandsSeparator;

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Unsupported settings schema.');
    }

    final serverUrl = json['serverUrl'];
    final languageCode = json['languageCode'];
    final currencyCode = json['currencyCode'];
    final datePattern = json['datePattern'];
    final decimalSeparator = json['decimalSeparator'];
    final thousandsSeparator = json['thousandsSeparator'];

    if (serverUrl != null &&
        (serverUrl is! String || ServerUrlValidator.parse(serverUrl) == null)) {
      throw const FormatException('Invalid saved server URL.');
    }
    if (languageCode != 'fr') {
      throw const FormatException('Unsupported saved language.');
    }
    if (!supportedCurrencies.contains(currencyCode)) {
      throw const FormatException('Unsupported saved currency.');
    }
    if (!supportedDatePatterns.contains(datePattern)) {
      throw const FormatException('Unsupported saved date format.');
    }
    if (!supportedSeparators.contains(decimalSeparator) ||
        !supportedSeparators.contains(thousandsSeparator) ||
        decimalSeparator == thousandsSeparator) {
      throw const FormatException('Invalid saved number separators.');
    }

    return AppSettings(
      serverUrl: serverUrl as String?,
      languageCode: languageCode as String,
      currencyCode: currencyCode as String,
      datePattern: datePattern as String,
      decimalSeparator: decimalSeparator as String,
      thousandsSeparator: thousandsSeparator as String,
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'serverUrl': serverUrl,
    'languageCode': languageCode,
    'currencyCode': currencyCode,
    'datePattern': datePattern,
    'decimalSeparator': decimalSeparator,
    'thousandsSeparator': thousandsSeparator,
  };

  AppSettings copyWith({
    String? serverUrl,
    bool clearServerUrl = false,
    String? languageCode,
    String? currencyCode,
    String? datePattern,
    String? decimalSeparator,
    String? thousandsSeparator,
  }) {
    return AppSettings(
      serverUrl: clearServerUrl ? null : serverUrl ?? this.serverUrl,
      languageCode: languageCode ?? this.languageCode,
      currencyCode: currencyCode ?? this.currencyCode,
      datePattern: datePattern ?? this.datePattern,
      decimalSeparator: decimalSeparator ?? this.decimalSeparator,
      thousandsSeparator: thousandsSeparator ?? this.thousandsSeparator,
    );
  }
}
