import '../config/app_settings.dart';

class RegionalFormatter {
  const RegionalFormatter(this.settings);

  final AppSettings settings;

  String formatDate(DateTime date) {
    final parts = {
      'dd': date.day.toString().padLeft(2, '0'),
      'MM': date.month.toString().padLeft(2, '0'),
      'yyyy': date.year.toString().padLeft(4, '0'),
    };
    return settings.datePattern.replaceAllMapped(
      RegExp(r'yyyy|MM|dd'),
      (match) => parts[match.group(0)]!,
    );
  }

  String formatNumber(num value, {int? fractionDigits}) {
    final digits = fractionDigits ?? (settings.currencyCode == 'XAF' ? 0 : 2);
    final fixed = value.abs().toStringAsFixed(digits).split('.');
    final integer = fixed.first;
    final groups = <String>[];
    for (var end = integer.length; end > 0; end -= 3) {
      final start = (end - 3).clamp(0, integer.length);
      groups.insert(0, integer.substring(start, end));
    }

    final sign = value < 0 ? '-' : '';
    final whole = groups.join(settings.thousandsSeparator);
    if (digits == 0) {
      return '$sign$whole';
    }
    return '$sign$whole${settings.decimalSeparator}${fixed.last}';
  }

  String formatCurrency(num value) =>
      '${formatNumber(value)} ${settings.currencyCode}';
}
