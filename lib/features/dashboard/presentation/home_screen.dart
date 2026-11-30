import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/app_brand_logo.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 28,
              ),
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
                          const AppText(
                            'GESTION DE COMMERCE',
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
                  const AppText(
                    'La gestion de votre commerce',
                    variant: AppTextVariant.title,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 5),
                  const AppText(
                    'en toute simplicité.',
                    variant: AppTextVariant.display,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 13),
                  AppText(
                    'Une expérience claire et agréable pour vous accompagner au quotidien.',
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
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'Pensé pour votre activité',
                                variant: AppTextVariant.title,
                              ),
                              SizedBox(height: 4),
                              AppText(
                                'Vos essentiels, dans une interface simple et soignée.',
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
                    'Bienvenue dans votre espace MyTMPOS',
                    variant: AppTextVariant.label,
                    color: colorScheme.onSurface.withValues(alpha: 0.62),
                    textAlign: TextAlign.center,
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
