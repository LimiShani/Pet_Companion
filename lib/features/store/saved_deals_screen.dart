import '../../access/feature_gate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/coral_header.dart';
import '../../widgets/empty_state.dart';
import '../../services/store/data/deal.dart';
import '../../services/store/state/store_providers.dart';
import '../../presentation/store_strings.dart';
import 'widgets/deal_grid.dart';
import '../../widgets/app_loader.dart';

/// The deals the signed-in user saved with the heart. Never narrowed to
/// one pet: what was saved for the cat stays in view while shopping for
/// the dog.
class SavedDealsScreen extends ConsumerWidget {
  const SavedDealsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'store.deals.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final l10n = context.storeL10n;
    final saved = ref.watch(savedDealsProvider);
    final savedIds = ref.watch(savedDealIdsProvider);

    final loading =
        (saved.isLoading && !saved.hasValue) ||
        (savedIds.isLoading && !savedIds.hasValue);
    final failed =
        !loading &&
        ((saved.hasError && !saved.hasValue) ||
            (savedIds.hasError && !savedIds.hasValue));
    final deals = saved.value ?? const <Deal>[];

    final Widget body;
    if (loading) {
      body = const Center(child: AppLoader());
    } else if (failed) {
      body = EmptyState(
        icon: Icons.cloud_off_rounded,
        title: l10n.couldNotLoadSaved,
        message: storeErrorText(context, (saved.error ?? savedIds.error)!),
        actionLabel: context.l10n.commonTryAgain,
        onAction: () {
          ref.invalidate(savedDealIdsProvider);
          ref.read(dealsProvider.notifier).refresh();
        },
      );
    } else if (deals.isEmpty) {
      body = EmptyState(
        icon: Icons.favorite_border_rounded,
        title: l10n.noSavedDealsTitle,
        message: l10n.noSavedDealsMessage,
        actionLabel: l10n.browseDeals,
        onAction: () => Navigator.of(context).maybePop(),
      );
    } else {
      body = CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.screen,
                16,
                AppSpacing.screen,
                12,
              ),
              child: Text(
                l10n.savedCount(deals.length),
                style: AppText.secondary.copyWith(
                  color: AppColors.brown,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverDealGrid(deals: deals, showAnimals: true),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      );
    }

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoralHeader(title: l10n.savedDeals, showBack: true),
          Expanded(child: body),
        ],
      ),
    );
  }
}
