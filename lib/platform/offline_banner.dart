import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../access/access_provider.dart';
import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon.dart';
import 'offline_store.dart';

/// Above every page while kept data is on screen: since when it may be out
/// of date. Asks the server again on a tap, and by itself every
/// [checkEvery].
class OfflineBannerHost extends ConsumerStatefulWidget {
  const OfflineBannerHost({super.key, required this.child});

  final Widget child;

  static const bannerKey = Key('offline-banner');
  static const checkEvery = Duration(seconds: 15);

  @override
  ConsumerState<OfflineBannerHost> createState() => _OfflineBannerHostState();
}

class _OfflineBannerHostState extends ConsumerState<OfflineBannerHost> {
  Timer? _timer;

  void _check() => ref.read(accessProvider.notifier).refresh();

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final since = ref.watch(offlineSinceProvider);
    // Listened to here, so it counts also while no page watches it.
    ref.watch(onlineAgainProvider);
    if (since == null) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(OfflineBannerHost.checkEvery, (_) => _check());
    }
    final media = MediaQuery.of(context);
    // The same tree with and without the banner, so the pages keep their
    // state when it comes and goes.
    return Column(
      children: [
        since == null
            ? const SizedBox.shrink()
            : _Banner(since: since, onTap: _check),
        Expanded(
          child: MediaQuery(
            data: since == null ? media : media.removePadding(removeTop: true),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.since, required this.onTap});

  final DateTime since;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final format = AppFormat.of(context);
    final now = DateTime.now();
    final today =
        since.year == now.year &&
        since.month == now.month &&
        since.day == now.day;
    final when = today
        ? format.time(since)
        : '${format.date(since)}, ${format.time(since)}';
    return Material(
      key: OfflineBannerHost.bannerKey,
      color: AppColors.yellow,
      child: InkWell(
        onTap: onTap,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                const AppIcon(
                  Icons.cloud_off_rounded,
                  size: 20,
                  color: AppColors.ink,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      context.l10n.offlineBanner(when),
                      style: AppText.secondary.copyWith(color: AppColors.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
