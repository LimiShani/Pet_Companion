import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../platform/feature_module.dart';
import '../../platform/feature_ui.dart';
import '../../l10n/l10n.dart';
import '../../widgets/wegotpets_icon.dart';
import '../../services/store/data/deal.dart';
import '../../services/store/state/store_providers.dart';
import 'share_deal_screen.dart';
import 'store_routes.dart';
import '../../navigation/tab_pages.dart';

final storeModule = FeatureModule(
  id: 'store',
  tab: FeatureTab(
    capability: 'store.deals.view',
    glyph: WeGotPetsGlyph.shop,
    label: (c) => c.l10n.navStore,
    routes: storeRoutes,
    area: AppArea.store,
  ),
  // The Store tab's "+" (basket and budget add their rows after it).
  add: {
    AddTab.store: [
      AddEntry(
        id: 'share-deal',
        capability: 'store.deals.share',
        area: AppArea.store,
        icon: Icons.local_offer_rounded,
        label: (c) => c.storeL10n.shareADeal,
        order: 0,
        open: (c, r) => openShareDeal(c),
      ),
    ],
  },
  actions: {
    'store-category': FeatureAction.task(
      capability: 'store.deals.view',
      open: (c, r) async {
        ProviderScope.containerOf(
            c,
            listen: false,
          ).read(storeFilterProvider.notifier)
          ..clear()
          ..setAllAnimals(false)
          ..setCategory(r.value<DealCategory>('category'));
        Navigator.of(c).maybePop();
        closeTabPages(c);
        GoRouter.maybeOf(c)?.go(StoreRoutes.root);
      },
    ),
  },
);
