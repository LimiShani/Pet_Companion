import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'household_screen.dart';
import 'join_screen.dart';
import '../../navigation/tab_pages.dart';

/// The Household pages. [openHousehold] opens the first inside a tab; these
/// are where a link lands.
abstract final class HouseholdRoutes {
  static const household = '/household';

  /// The join page; `/join/<code>` is the invitation link's path.
  static const join = '/join';
  static String joinCode(String code) => '$join/$code';
}

final householdRoutes = <RouteBase>[
  GoRoute(
    path: HouseholdRoutes.household,
    builder: (context, state) => const HouseholdScreen(),
  ),
  GoRoute(
    path: HouseholdRoutes.join,
    builder: (context, state) => const JoinHouseholdScreen(),
  ),
  GoRoute(
    path: '${HouseholdRoutes.join}/:code',
    builder: (context, state) =>
        JoinHouseholdScreen(code: state.pathParameters['code']),
  ),
];

/// Opens the Household page inside the current tab.
Future<void> openHousehold(BuildContext context) => openTabRoute(
  context,
  HouseholdRoutes.household,
  (_) => const HouseholdScreen(),
);

/// Opens the join page, with [code] filled in when there is one: a form,
/// so over the whole app.
Future<void> openJoinHousehold(BuildContext context, {String? code}) async {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    await router.push<void>(
      code == null ? HouseholdRoutes.join : HouseholdRoutes.joinCode(code),
    );
  } else {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (_) => JoinHouseholdScreen(code: code)),
    );
  }
}
