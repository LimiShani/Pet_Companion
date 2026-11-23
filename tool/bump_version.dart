// Sets the app's version for the next build: today's date and the build
// number one higher than before.
//
//   dart run tool/bump_version.dart          today, build + 1
//   dart run tool/bump_version.dart --check  print the current version only
//
// The version people see is [year].[month].[day].[build], for example
// 2026.11.23.2. In pubspec.yaml it is written `version: 2026.11.23+2`:
// Apple allows only three numbers in the version name, so the build is the
// separate build number (Android's versionCode, iOS's CFBundleVersion),
// and the app joins them for display (lib/platform/app_version.dart).
//
// The build number never resets: it counts every build since development
// began, not builds per day, so it always grows, which Android requires of
// an update (and Google Play of every upload). Months and days have no
// leading zero (2026.1.5), as version numbers do not allow one.
import 'dart:io';

void main(List<String> args) {
  final file = File('pubspec.yaml');
  final text = file.readAsStringSync();
  // Spaces and tabs only: \s would also take the line break and the blank
  // line after it.
  final line = RegExp(r'^version:[ \t]*(\S+)[ \t]*\r?$', multiLine: true);
  final match = line.firstMatch(text);
  if (match == null) {
    stderr.writeln('pubspec.yaml has no "version:" line.');
    exit(1);
  }
  final current = match.group(1)!;
  final plus = current.indexOf('+');
  final build = plus < 0 ? 1 : int.tryParse(current.substring(plus + 1)) ?? 1;
  if (args.contains('--check')) {
    stdout.writeln('Version ${_shown(current)} (pubspec: $current)');
    return;
  }
  final now = DateTime.now();
  final next = '${now.year}.${now.month}.${now.day}+${build + 1}';
  file.writeAsStringSync(
    text.replaceRange(match.start, match.end, 'version: $next'),
  );
  stdout.writeln(
    'Version ${_shown(current)} -> ${_shown(next)} (pubspec: $next)',
  );
}

String _shown(String pubspec) => pubspec.replaceFirst('+', '.');
