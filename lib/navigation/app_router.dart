import '../platform/feature_module.dart';
import '../features/auth/reset_password_screen.dart';
import '../access/access_provider.dart';
import '../access/access_unavailable_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';
import '../features/auth/check_inbox_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/signup_screen.dart';
import '../features/auth/splash_screen.dart';
import '../features/home/home_screen.dart';
import '../features/settings/settings_routes.dart';
import '../features/settings/you_screen.dart';
import '../state/pets_provider.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/swipe_switcher.dart';
import 'tab_pages.dart';

abstract final class AppRoutes {
  static const resetPassword = '/reset-password';
  static const accessUnavailable = '/access-unavailable';
  static const splash = '/';
  static const login = '/login';
  static const signUp = '/signup';
  static const checkInbox = '/check-inbox';
  static const home = '/home';
  static const health = '/health';
  static const community = '/community';
  static const store = '/store';

  static const _public = {login, signUp, checkInbox};
  static bool isPublic(String location) => _public.contains(location);
}

/// The app's router. Built once; auth changes re-run [_redirect] through
/// [refreshListenable] instead of rebuilding the router.
final routerProvider = Provider<GoRouter>((ref) {
  final modules = ref.watch(featureModulesProvider);
  final tabs = modules.where((m) => m.tab != null).map((m) => m.tab!).toList();
  // One per branch (Home first): the shell asks a branch's navigator
  // whether a page is open inside the tab before a swipe changes tabs.
  final branchKeys = [
    for (var i = 0; i <= tabs.length; i++) GlobalKey<NavigatorState>(),
  ];
  final refresh = _RouterRefresh();
  ref.listen(authControllerProvider, (_, _) => refresh.ping());
  // The first-pet gate: loading, failed, no pet yet, or ready for the tabs.
  ref.listen(passwordRecoveryProvider, (_, _) => refresh.ping());
  ref.listen(accessProvider, (_, _) => refresh.ping());
  ref.listen(installedFeaturesProvider, (_, _) => refresh.ping());
  ref.listen(petsGateProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => _redirect(ref, state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, _) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.accessUnavailable,
        builder: (_, _) => const AccessUnavailableScreen(),
      ),
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.checkInbox,
        // The address travels in `extra`, never in the location.
        builder: (context, state) =>
            CheckInboxScreen(email: state.extra as String? ?? ''),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            _AppShell(shell: shell, tabs: tabs, branchKeys: branchKeys),
        branches: [
          StatefulShellBranch(
            navigatorKey: branchKeys[0],
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          for (final (i, tab) in tabs.indexed)
            StatefulShellBranch(
              navigatorKey: branchKeys[i + 1],
              routes: tab.routes,
            ),
        ],
      ),
      // Beside the tabs: the first-pet welcome and the add-a-pet flow, and
      // the locations of pages that open inside a tab when there is one (My
      // pets, a pet's profile, Household; see tab_pages.dart).
      for (final module in modules) ...module.routes,
      // The same for the You page (behind the avatar of every header),
      // Settings, About and Admin tools.
      ...settingsRoutes,
    ],
  );
});

/// Sends signed-out users to the login screen, signed-in users away from
/// it, and everyone to the splash while the session is still loading. A
/// signed-in owner reaches the tabs once their pets are loaded and there is
/// at least one; until then the first-pet welcome is all they can open.
String? _redirect(Ref ref, String location) {
  final auth = ref.read(authControllerProvider);
  final restoring = auth.isLoading && !auth.hasValue && !auth.hasError;
  if (restoring) return location == AppRoutes.splash ? null : AppRoutes.splash;

  final signedIn = auth.value != null;
  if (!signedIn) return AppRoutes.isPublic(location) ? null : AppRoutes.login;

  if (ref.read(passwordRecoveryProvider)) {
    return location == AppRoutes.resetPassword ? null : AppRoutes.resetPassword;
  }
  if (location == AppRoutes.resetPassword) return AppRoutes.home;
  final access = ref.read(accessProvider);
  if (access.isLoading) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }
  if (access.hasError) {
    return location == AppRoutes.accessUnavailable
        ? null
        : AppRoutes.accessUnavailable;
  }
  if (location == AppRoutes.accessUnavailable) return AppRoutes.home;
  final routeCapability = location.startsWith('/health')
      ? 'health.records.view|health.schedule.view|health.emergency.view'
      : location.startsWith('/community/chat')
      ? 'community.chat.view'
      : location.startsWith('/community/guide')
      ? 'community.guides.view'
      : location.startsWith('/community')
      ? 'community.feed.view|community.chat.view|community.guides.view'
      : location.startsWith('/outside')
      ? 'community.parks.view|community.meetups.view'
      : location.startsWith('/store')
      ? 'store.deals.view'
      : null;
  if (routeCapability != null && !canUse(ref, routeCapability)) {
    return AppRoutes.home;
  }

  switch (ref.read(petsGateProvider)) {
    case PetsGate.loading:
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    case PetsGate.failed:
      if (!canUse(ref, 'pets.view')) {
        return location == AppRoutes.home ? null : AppRoutes.home;
      }
      return location == '/welcome' ? null : '/welcome';
    case PetsGate.empty:
      if (!canUse(ref, 'pets.edit')) {
        return location == AppRoutes.home ? null : AppRoutes.home;
      }
      return (location == '/welcome' || location == '/pets/new')
          ? null
          : '/welcome';
    case PetsGate.ready:
      final leave =
          AppRoutes.isPublic(location) ||
          location == AppRoutes.splash ||
          location == '/welcome';
      return leave ? AppRoutes.home : null;
  }
}

class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Scaffold shared by the four tabs: keeps each tab's state and hosts the
/// bottom navigation bar. On a tab's root page a sideways swipe goes to
/// the neighbouring tab on that side of the bar ([SwipeSwitcher]).
class _AppShell extends ConsumerStatefulWidget {
  const _AppShell({
    required this.shell,
    required this.tabs,
    required this.branchKeys,
  });
  final List<FeatureTab> tabs;

  final StatefulNavigationShell shell;

  /// The navigator of each branch, Home first.
  final List<GlobalKey<NavigatorState>> branchKeys;

  /// The index of the Home branch.
  static const _homeTab = 0;

  @override
  ConsumerState<_AppShell> createState() => _AppShellState();
}

/// The phone's back button: a page open inside a tab closes first (its own
/// navigator handles that); at the root of any other tab, back goes to
/// Home; only on Home does it leave the app.
///
/// On Android 14+ (predictive back, the default from Android 16) the app
/// gets the back press only if it told the system beforehand that it will
/// handle it. Flutter says so from the navigators' [NavigationNotification]s,
/// and the tabs' own navigators, which have nothing to close at their
/// root, report "cannot pop": the system then closed the app from the root
/// of every tab. Away from Home this shell turns their reports into "can
/// pop", and says so itself whenever the tab changes.
class _AppShellState extends ConsumerState<_AppShell> implements TabHost {
  late final TabHostHolder _holder = ref.read(tabHostProvider);

  /// The page the tabs are on: not the current one while a form or a sheet
  /// covers them.
  ModalRoute<Object?>? _route;

  @override
  NavigatorState? get openTab => _route?.isCurrent ?? false
      ? widget.branchKeys[widget.shell.currentIndex].currentState
      : null;

  @override
  void closePages() => widget.branchKeys.forEach(_closePagesOf);

  /// The tab's own pages are the router's; what [openTabPage] opened over
  /// them is not.
  void _closePagesOf(GlobalKey<NavigatorState> tab) =>
      tab.currentState?.popUntil((route) => route.settings is Page);

  @override
  Widget youPage(BuildContext context) => const YouScreen();

  bool get _onHome => widget.shell.currentIndex == _AppShell._homeTab;

  /// A page is open inside the current tab (its own navigator can pop),
  /// so a swipe there is the page's, not the bar's.
  bool get _insideTab =>
      widget.branchKeys[widget.shell.currentIndex].currentState?.canPop() ??
      false;

  /// The visible tab [steps] away from the current one, going round the
  /// bar (it hides a tab the account may not use).
  int? _neighbour(int steps) {
    final visible = [
      _AppShell._homeTab,
      for (final (i, tab) in widget.tabs.indexed)
        if (ref.watch(capabilityProvider(tab.capability))) i + 1,
    ];
    final next = SwipeSwitcher.looped(
      visible.indexOf(widget.shell.currentIndex),
      visible.length,
      steps,
    );
    return next == null ? null : visible[next];
  }

  VoidCallback? _swipeTo(int? index) => index == null
      ? null
      : () {
          if (_insideTab) return;
          widget.shell.goBranch(index);
        };

  @override
  void initState() {
    super.initState();
    _holder.host = this;
    _report();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    if (identical(_holder.host, this)) _holder.host = null;
    super.dispose();
  }

  @override
  void didUpdateWidget(_AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shell.currentIndex != widget.shell.currentIndex) _report();
  }

  /// Tells the navigators above (and through them the system) whether back
  /// is handled here, once this frame is built.
  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        NavigationNotification(canHandlePop: !_onHome).dispatch(context);
      }
    });
  }

  bool _onChildNavigation(NavigationNotification notification) {
    if (_onHome || notification.canHandlePop) return false;
    const NavigationNotification(canHandlePop: true).dispatch(context);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    final onHome = _onHome;
    return NotificationListener<NavigationNotification>(
      onNotification: _onChildNavigation,
      child: PopScope(
        canPop: onHome,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) shell.goBranch(_AppShell._homeTab);
        },
        child: Scaffold(
          body: SwipeSwitcher(
            onPrevious: _swipeTo(_neighbour(-1)),
            onNext: _swipeTo(_neighbour(1)),
            child: shell,
          ),
          bottomNavigationBar: AppBottomNav(
            tabs: widget.tabs,
            currentIndex: shell.currentIndex,
            // Another tab opens as it was left; the open one goes back to
            // its first page.
            onSelect: (index) {
              final again = index == shell.currentIndex;
              if (again) _closePagesOf(widget.branchKeys[index]);
              shell.goBranch(index, initialLocation: again);
            },
          ),
        ),
      ),
    );
  }
}
