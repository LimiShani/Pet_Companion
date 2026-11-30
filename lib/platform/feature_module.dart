import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../access/access_provider.dart';
import 'feature_ui.dart';
import '../composition/modules.g.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_area.dart';
import '../widgets/wegotpets_icon.dart';

export '../theme/app_area.dart' show AppArea;

/// Feature implementations register contributions here. The app shell
/// consumes this contract and never constructs an optional feature itself.
class FeatureContribution {
  const FeatureContribution({
    required this.id,
    required this.capability,
    required this.builder,
    this.order = 0,
  });
  final String id;
  final String capability;
  final int order;
  final Widget Function(BuildContext context, String petId) builder;
}

class FeatureModule {
  const FeatureModule({
    required this.id,
    this.home = const [],
    this.menu = const [],
    this.actions = const {},
    this.slots = const {},
    this.routes = const [],
    this.tab,
    this.add = const {},
  });
  final String id;
  final List<FeatureContribution> home;
  final List<FeatureContribution> menu;
  final Map<String, FeatureAction> actions;
  final Map<String, FeatureSlot> slots;
  final FeatureTab? tab;

  /// The rows this module puts in a tab's Add sheet (the tab's one "+"),
  /// by tab ([AddTab]). A tab lists the rows of every installed module, so
  /// it never imports the features behind them.
  final Map<String, List<AddEntry>> add;
  final List<RouteBase> routes;
}

class FeatureTab {
  const FeatureTab({
    required this.capability,
    required this.glyph,
    required this.label,
    required this.routes,
    required this.area,
    this.badge,
  });
  final String capability;
  final WeGotPetsGlyph glyph;

  /// A count on the tab's icon (unread messages); 0 shows none. The bar
  /// listens to it on the container, never paused, so the count stays
  /// current while a full-screen page covers the bar.
  final ProviderListenable<int>? badge;

  /// The tab's colour in the bottom bar (see [AppArea]).
  final AppArea area;
  final String Function(BuildContext context) label;
  final List<RouteBase> routes;
}

final featureModulesProvider = Provider<List<FeatureModule>>(
  (ref) => builtInFeatureModules,
);

class FeatureContributions extends ConsumerWidget {
  const FeatureContributions({
    super.key,
    required this.petId,
    this.menu = false,
  });
  final String petId;
  final bool menu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(accessProvider);
    final contributions = [
      for (final module in ref.watch(featureModulesProvider))
        for (final item in menu ? module.menu : module.home)
          if (ref.watch(capabilityProvider(item.capability))) item,
    ]..sort((a, b) => a.order.compareTo(b.order));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in contributions)
          KeyedSubtree(
            key: ValueKey(item.id),
            child: item.builder(context, petId),
          ),
      ],
    );
  }
}
