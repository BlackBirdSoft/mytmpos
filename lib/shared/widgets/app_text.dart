import 'package:material_ui/material_ui.dart';

enum AppTextVariant { display, title, body, label, button }

class AppText extends StatelessWidget {
  const AppText(
    this.text, {
    super.key,
    this.variant = AppTextVariant.body,
    this.color,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final AppTextVariant variant;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = switch (variant) {
      AppTextVariant.display => theme.textTheme.headlineSmall,
      AppTextVariant.title => theme.textTheme.titleMedium,
      AppTextVariant.body => theme.textTheme.bodyLarge,
      AppTextVariant.label => theme.textTheme.labelLarge,
      AppTextVariant.button => const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
    };

    final defaultColor = switch (variant) {
      AppTextVariant.label => theme.colorScheme.primary,
      AppTextVariant.button => theme.colorScheme.onPrimary,
      _ => theme.colorScheme.onSurface,
    };

    return Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style?.copyWith(color: color ?? defaultColor),
    );
  }
}
