import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The tabs, for whatever opens a page inside one. The app's shell is it
/// (see `app_router.dart`).
abstract interface class TabHost {
  /// The navigator of the tab on screen; `null` while something covers the
  /// tabs (a form, a sheet), where a page inside a tab would open unseen.
  NavigatorState? get openTab;

  /// Closes every page opened inside a tab with [openTabPage].
  void closePages();

  /// The You page, for the avatar of every header.
  Widget youPage(BuildContext context);
}

/// Where the shell signs in while it is on the screen.
class TabHostHolder {
  TabHost? host;
}

final tabHostProvider = Provider<TabHostHolder>((_) => TabHostHolder());

/// The tabs, or `null` where there are none: before sign-in, on the welcome,
/// and for a widget shown on its own.
TabHost? tabHostOf(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(tabHostProvider).host;

/// Opens a page inside the current tab, so the bottom bar stays: the way to
/// open anything an owner reads or browses. Where no tab is on the screen
/// (from a full-screen page, before sign-in) it opens over everything.
///
/// Forms, pickers and the photo viewer do not open here but on the root
/// navigator: with the bar in reach, one tap would leave what was typed.
Future<T?> openTabPage<T>(BuildContext context, WidgetBuilder builder) =>
    (tabHostOf(context)?.openTab ?? Navigator.of(context, rootNavigator: true))
        .push<T>(MaterialPageRoute(builder: builder));

/// As [openTabPage] for a page that also has a [location] of its own. Away
/// from the tabs the app's router opens it there.
Future<void> openTabRoute(
  BuildContext context,
  String location,
  WidgetBuilder builder,
) async {
  final router = GoRouter.maybeOf(context);
  if (router == null || tabHostOf(context)?.openTab != null) {
    await openTabPage<void>(context, builder);
  } else {
    await router.push<void>(location);
  }
}

/// Closes the pages open inside the tabs. For a jump to a tab's own page
/// (`router.go('/health')`): a page left open there would cover it.
void closeTabPages(BuildContext context) => tabHostOf(context)?.closePages();
