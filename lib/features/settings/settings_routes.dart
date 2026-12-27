import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/coral_header.dart' show HeaderAvatar;
import 'about_screen.dart';
import 'admin_tools_screen.dart';
import 'settings_pages.dart';
import 'settings_screen.dart';
import 'you_screen.dart';
import '../../navigation/tab_pages.dart';

/// The locations of the You page, Settings (and its Language, Week and
/// Notifications pages), About and Admin tools. Only the router uses them;
/// the rest of the app opens the pages with [openYou] and [openSettings]
/// (and the headers' [HeaderAvatar]).
abstract final class SettingsRoutes {
  static const you = HeaderAvatar.route;
  static const root = '/settings';
  static const language = '/settings/language';
  static const week = '/settings/week';
  static const notifications = '/settings/notifications';
  static const about = '/about';
  static const admin = '/admin';
}

/// The same pages beside the tabs, for a location opened from outside. In
/// the app they open inside the current tab (see [openTabRoute]).
final settingsRoutes = <RouteBase>[
  GoRoute(
    path: SettingsRoutes.you,
    builder: (context, state) => const YouScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.root,
    builder: (context, state) => const SettingsScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.language,
    builder: (context, state) => const LanguageSettingsScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.week,
    builder: (context, state) => const WeekSettingsScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.notifications,
    builder: (context, state) => const NotificationSettingsScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.about,
    builder: (context, state) => const AboutScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.admin,
    builder: (context, state) => const AdminToolsScreen(),
  ),
];

/// Opens the You page (the avatar of every header) inside the current tab.
/// Completes when it is closed.
Future<void> openYou(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.you,
  (_) => const YouScreen(),
);

/// Opens the Settings page. Completes when it is closed.
Future<void> openSettings(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.root,
  (_) => const SettingsScreen(),
);

/// Opens Settings > Language.
Future<void> openLanguageSettings(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.language,
  (_) => const LanguageSettingsScreen(),
);

/// Opens Settings > Week.
Future<void> openWeekSettings(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.week,
  (_) => const WeekSettingsScreen(),
);

/// Opens Settings > Notifications.
Future<void> openNotificationSettings(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.notifications,
  (_) => const NotificationSettingsScreen(),
);

/// Opens the About page.
Future<void> openAbout(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.about,
  (_) => const AboutScreen(),
);

/// Opens the Admin tools page.
Future<void> openAdminTools(BuildContext context) => openTabRoute(
  context,
  SettingsRoutes.admin,
  (_) => const AdminToolsScreen(),
);
