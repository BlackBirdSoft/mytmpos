import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/network/server_diagnostics.dart';
import 'app_text.dart';

class DiagnosticResultTile extends StatelessWidget {
  const DiagnosticResultTile({
    required this.title,
    required this.result,
    this.showTechnicalDetail = false,
    super.key,
  });

  final String title;
  final DiagnosticCheck result;
  final bool showTechnicalDetail;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (result.state) {
      DiagnosticState.operational => (
        Icons.check_circle_outline,
        scheme.primary,
      ),
      DiagnosticState.warning => (Icons.warning_amber_rounded, scheme.tertiary),
      DiagnosticState.error => (Icons.error_outline, scheme.error),
      DiagnosticState.notChecked => (
        Icons.help_outline,
        scheme.onSurfaceVariant,
      ),
    };

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: AppText(title, variant: AppTextVariant.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(strings.text(result.messageKey)),
          if (showTechnicalDetail && result.technicalDetail != null)
            AppText(
              result.technicalDetail!,
              color: scheme.onSurface.withValues(alpha: 0.62),
            ),
        ],
      ),
    );
  }
}
