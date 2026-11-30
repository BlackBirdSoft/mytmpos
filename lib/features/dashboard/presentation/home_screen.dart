import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_brand_logo.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({required this.onStartConfiguration, super.key});

  final VoidCallback onStartConfiguration;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final strings = AppLocalizations.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.brandOrange,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 9),
                          AppText(
                            strings.text('brandCategory'),
                            variant: AppTextVariant.label,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    padding: const EdgeInsets.all(10),
                    child: const AppBrandLogo(size: 220),
                  ),
                  const SizedBox(height: 27),
                  AppText(
                    strings.text('welcomeTitle'),
                    variant: AppTextVariant.title,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 5),
                  AppText(
                    strings.text('welcomeTagline'),
                    variant: AppTextVariant.display,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 13),
                  AppText(
                    strings.text('welcomeDescription'),
                    color: colorScheme.onSurface.withValues(alpha: 0.72),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.brandOrange.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: AppColors.brandOrange,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                strings.text('brandCardTitle'),
                                variant: AppTextVariant.title,
                              ),
                              SizedBox(height: 4),
                              AppText(
                                strings.text('brandCardDescription'),
                                variant: AppTextVariant.body,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  AppText(
                    strings.text('welcomeSpace'),
                    variant: AppTextVariant.label,
                    color: colorScheme.onSurface.withValues(alpha: 0.62),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  AppButton(
                    label: strings.text('getStarted'),
                    onPressed: onStartConfiguration,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
