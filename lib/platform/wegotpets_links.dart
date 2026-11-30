/// WeGotPets' own web links: `https://<host>/p/<id>` and the like, which
/// open the page inside the app on a phone that has it (Android App Links,
/// iOS Universal Links) and a small page in the browser otherwise. The
/// host and the files it serves are described in `web_links/README.md`.
library;

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

/// The host shared links use (`wegotpets.co.il`: no scheme, no slash), or
/// '' while there is none, and shares then carry no WeGotPets link. Tests
/// override it.
final linkHostProvider = Provider<String>((ref) => AppConfig.linkHost);

/// What a link opens: the first part of its path, and the feature action
/// (with the name of its value) that opens the page in the app. The paths
/// are public and printed in messages people keep, so they never change;
/// the app's own routes may.
enum LinkKind {
  post('p', 'post', 'id'),
  guide('g', 'guide', 'guideId'),
  meetup('m', 'meetup', 'id'),
  join('join', 'join-household', 'code');

  const LinkKind(this.segment, this.action, this.valueKey);

  /// The path's first part: `/p/<id>`.
  final String segment;

  /// The [FeatureModule] action that opens it.
  final String action;

  /// The name the action reads the id under.
  final String valueKey;
}

/// One page a link names.
@immutable
class WeGotPetsLink {
  const WeGotPetsLink(this.kind, this.id);

  final LinkKind kind;
  final String id;

  /// The values the feature action reads.
  Map<String, Object?> get values => {kind.valueKey: id};

  @override
  bool operator ==(Object other) =>
      other is WeGotPetsLink && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => 'WeGotPetsLink(${kind.name}, $id)';
}

/// The ids a link may carry: what the database and the sample data use
/// (UUIDs, `p4`, `demo-meetup-priya`, invite codes). Anything else in an
/// incoming link is not ours.
final _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// The link to [kind] [id] on [host], or null without a host or for an id
/// a link cannot carry.
Uri? weGotPetsLink(String host, LinkKind kind, String id) {
  if (host.isEmpty || !_idPattern.hasMatch(id)) return null;
  return Uri(scheme: 'https', host: host, pathSegments: [kind.segment, id]);
}

/// The page [uri] names, or null for anything else: another host, plain
/// http, a path of other parts, an id with other characters. The query and
/// the fragment are ignored (messaging apps sometimes add tracking).
WeGotPetsLink? parseWeGotPetsLink(Uri uri, {required String host}) {
  if (host.isEmpty || uri.scheme != 'https') return null;
  if (uri.host.toLowerCase() != host.toLowerCase()) return null;
  if (uri.hasPort && uri.port != 443) return null;
  final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  if (parts.length != 2 || !_idPattern.hasMatch(parts[1])) return null;
  for (final kind in LinkKind.values) {
    if (kind.segment == parts[0]) return WeGotPetsLink(kind, parts[1]);
  }
  return null;
}

/// The link to [kind] [id] from inside a widget, or null while the app
/// has no link host.
Uri? linkFor(BuildContext context, LinkKind kind, String id) => weGotPetsLink(
  ProviderScope.containerOf(context, listen: false).read(linkHostProvider),
  kind,
  id,
);

/// The links the phone opens the app with.
abstract class IncomingLinks {
  /// The link that started the app, if one did, then every link that
  /// arrives while it runs.
  Stream<Uri> get links;
}

/// Android's and iOS's links, through app_links (the plugin
/// supabase_flutter already listens with, for the password-reset link).
class PhoneIncomingLinks implements IncomingLinks {
  PhoneIncomingLinks([AppLinks? appLinks]) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Stream<Uri> get links async* {
    Uri? initial;
    try {
      initial = await _appLinks.getInitialLink();
    } catch (_) {
      // No initial link to read on this platform.
    }
    if (initial != null) yield initial;
    // The stream may repeat the link that started the app, once.
    var first = true;
    await for (final uri in _appLinks.uriLinkStream.handleError((_) {})) {
      final repeat = first && uri == initial;
      first = false;
      if (!repeat) yield uri;
    }
  }
}

/// The phone's links; null in tests and on the web, where the address bar
/// is the link.
final incomingLinksProvider = Provider<IncomingLinks?>((ref) => null);
