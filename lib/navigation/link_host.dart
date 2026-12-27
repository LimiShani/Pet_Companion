import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';
import '../platform/feature_ui.dart';
import '../platform/wegotpets_links.dart';
import '../state/pets_provider.dart';
import 'app_router.dart';
import 'tab_pages.dart';

/// Opens the page a WeGotPets link names (`https://<host>/p/<id>`, see
/// [parseWeGotPetsLink]) when the phone hands one to the app.
///
/// A link that comes before the tabs are on screen (signed out, the
/// session still loading, the first pet not added yet) waits, and opens
/// once they are, so a friend who installs the app from a shared link
/// lands on what was shared after signing up. Only the latest link waits.
/// A page the account may not see, or a feature this build leaves out,
/// opens Home instead.
///
/// Without [incomingLinksProvider] (tests, the web) it is just [child].
class IncomingLinkHost extends ConsumerStatefulWidget {
  const IncomingLinkHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<IncomingLinkHost> createState() => _IncomingLinkHostState();
}

class _IncomingLinkHostState extends ConsumerState<IncomingLinkHost> {
  StreamSubscription<Uri>? _subscription;
  GoRouter? _router;
  WeGotPetsLink? _waiting;

  @override
  void initState() {
    super.initState();
    final links = ref.read(incomingLinksProvider);
    if (links == null) return;
    _subscription = links.links.listen(_arrived, onError: (_) {});
    // After the first frame: the router has started.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = ref.read(routerProvider);
      _router = router;
      router.routerDelegate.addListener(_openWaiting);
      _openWaiting();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _router?.routerDelegate.removeListener(_openWaiting);
    super.dispose();
  }

  void _arrived(Uri uri) {
    final link = parseWeGotPetsLink(uri, host: ref.read(linkHostProvider));
    if (link == null) return;
    _waiting = link;
    _openWaiting();
  }

  /// Signed in, the pets loaded, and the tabs (or a page above them) on
  /// screen: not the splash, the sign-in pages or the first-pet welcome.
  bool get _ready {
    final router = _router;
    if (router == null ||
        ref.read(authControllerProvider).value == null ||
        ref.read(petsGateProvider) != PetsGate.ready) {
      return false;
    }
    final path = router.routerDelegate.currentConfiguration.uri.path;
    return path.isNotEmpty &&
        path != AppRoutes.splash &&
        !AppRoutes.isPublic(path) &&
        path != '/welcome' &&
        path != '/pets/new';
  }

  void _openWaiting() {
    final link = _waiting;
    if (link == null || !_ready) return;
    _waiting = null;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) _open(link);
      })
      // An app sitting still on Home draws no next frame by itself.
      ..scheduleFrame();
  }

  Future<void> _open(WeGotPetsLink link) async {
    final router = ref.read(routerProvider);
    // Close what is open over the pages (a sheet, a dialog, a pushed page).
    router.routerDelegate.navigatorKey.currentState?.popUntil(
      (route) => route.settings is Page,
    );
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    closeTabPages(context);
    if (!canOpenFeature(context, link.kind.action)) {
      router.go(AppRoutes.home);
      return;
    }
    await openFeature<Object>(context, link.kind.action, '', link.values);
  }

  @override
  Widget build(BuildContext context) {
    if (_subscription != null) {
      ref.listen(authControllerProvider, (_, _) => _openWaiting());
      ref.listen(petsGateProvider, (_, _) => _openWaiting());
    }
    return widget.child;
  }
}
