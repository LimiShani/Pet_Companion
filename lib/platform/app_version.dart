import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The installed app's version as people read it: [year].[month].[day].[build],
/// for example "2026.11.23.2". The date comes from the version name and the
/// build number counts every build since development began (it never
/// resets); `dart run tool/bump_version.dart` sets both before a build.
/// Null where the platform does not tell (tests, a plain desktop run): the
/// label then shows nothing.
final appVersionProvider = FutureProvider<String?>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return versionText(info.version, info.buildNumber);
  } catch (_) {
    return null;
  }
});

/// "2026.11.23.2", or just the version when there is no separate build
/// number.
String versionText(String version, String buildNumber) =>
    buildNumber.isEmpty || buildNumber == version
    ? version
    : '$version.$buildNumber';
