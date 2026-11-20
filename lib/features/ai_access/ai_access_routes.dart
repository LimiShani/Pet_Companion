import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'connected_ai_screen.dart';
import 'connection_screen.dart';

/// The Connected AI pages: full screen, beside the tabs.
abstract final class AiAccessRoutes {
  static const connectedAi = '/connected-ai';

  /// One connection's page: its switches, what it did, Disconnect.
  static String connection(String id) => '$connectedAi/$id';
}

final aiAccessRoutes = <RouteBase>[
  GoRoute(
    path: AiAccessRoutes.connectedAi,
    builder: (context, state) => const ConnectedAiScreen(),
  ),
  GoRoute(
    path: '${AiAccessRoutes.connectedAi}/:id',
    builder: (context, state) =>
        ConnectionScreen(connectionId: state.pathParameters['id'] ?? ''),
  ),
];

/// Opens the Connected AI page above the current one.
Future<void> openConnectedAi(BuildContext context) => _push(
  context,
  AiAccessRoutes.connectedAi,
  (_) => const ConnectedAiScreen(),
);

/// Opens one connection's page.
Future<void> openConnection(BuildContext context, String id) => _push(
  context,
  AiAccessRoutes.connection(id),
  (_) => ConnectionScreen(connectionId: id),
);

Future<void> _push(
  BuildContext context,
  String location,
  WidgetBuilder builder,
) async {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    await router.push<void>(location);
  } else {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: builder));
  }
}
