import 'dart:math' as math;

import '../platform/feature_module.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import '../access/access_provider.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'wegotpets_icon.dart';

/// Bottom navigation: Home, Health, Community, Outside, Store. On a right-to-left
/// screen the row mirrors by itself, so Home sits on the right.
///
/// One pill sits behind the selected tab's icon and glides to the tapped
/// tab ([AppMotion.base]), taking that tab's area colour on the way; the
/// icon gives a small nudge as the pill arrives.
class AppBottomNav extends ConsumerWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    this.tabs,
  });

  final List<FeatureTab>? tabs;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// The pill behind the selected tab's icon, for tests.
  static const selectedPillKey = Key('nav-selected-pill');

  /// The count of unread messages on a tab.
  static const badgeKey = Key('nav-badge');

  /// The brand pack's line icons, each in its area's colour (see
  /// [AppArea]): the selected tab's icon sits on a pill of its area's fill,
  /// in ink; the others are stroked in the area's deep variant.
  static const _items = [
    WeGotPetsGlyph.home,
    WeGotPetsGlyph.health,
    WeGotPetsGlyph.community,
    WeGotPetsGlyph.shop,
  ];
  static const _areas = [
    AppArea.care,
    AppArea.health,
    AppArea.community,
    AppArea.store,
  ];

  /// Home's area: daily care.
  static const homeArea = AppArea.care;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final registered = tabs;
    final items = registered == null
        ? _items
        : [WeGotPetsGlyph.home, for (final tab in registered) tab.glyph];
    final areas = registered == null
        ? _areas
        : [homeArea, for (final tab in registered) tab.area];
    final visible = registered == null
        ? [
            true,
            ref.watch(
              capabilityProvider(
                'health.records.view|health.schedule.view|health.emergency.view',
              ),
            ),
            ref.watch(
              capabilityProvider(
                'community.feed.view|community.chat.view|community.guides.view',
              ),
            ),
            ref.watch(capabilityProvider('store.deals.view')),
          ]
        : [
            true,
            for (final tab in registered)
              ref.watch(capabilityProvider(tab.capability)),
          ];
    final labels = registered == null
        ? [l10n.navHome, l10n.navHealth, l10n.navCommunity, l10n.navStore]
        : [l10n.navHome, for (final tab in registered) tab.label(context)];
    // Where the selected tab sits among the tabs that are shown: -1 is the
    // first slot, +1 the last, whatever the direction.
    final shownCount = visible.where((v) => v).length;
    final shownIndex =
        visible.take(currentIndex + 1).where((v) => v).length - 1;
    final pillX = shownCount > 1
        ? -1 + 2 * math.max(shownIndex, 0) / (shownCount - 1)
        : 0.0;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.shellRadius),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F5B4636),
            blurRadius: 20,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          // Five tabs share the row: a narrower edge leaves each label
          // the room "Community" needs on a 320 px phone.
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
          child: Stack(
            children: [
              // The one pill, behind the row: it glides between the
              // visible tabs' icon slots.
              Positioned(
                top: _NavItem.topPadding,
                left: 0,
                right: 0,
                height: _NavItem.pillHeight,
                child: AnimatedAlign(
                  alignment: AlignmentDirectional(pillX, 0),
                  duration: AppMotion.of(context, AppMotion.base),
                  curve: AppMotion.curve,
                  child: FractionallySizedBox(
                    widthFactor: 1 / math.max(shownCount, 1),
                    child: Center(
                      child: AnimatedContainer(
                        key: AppBottomNav.selectedPillKey,
                        duration: AppMotion.of(context, AppMotion.base),
                        curve: AppMotion.curve,
                        width: _NavItem.pillWidth,
                        height: _NavItem.pillHeight,
                        decoration: ShapeDecoration(
                          color: areas[currentIndex].disc,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _Badges(
                // A count on a tab (Community's unread messages).
                sources: [
                  null,
                  for (final tab in registered ?? const <FeatureTab>[])
                    tab.badge,
                ],
                builder: (badges) => Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      if (visible[i])
                        Expanded(
                          child: _NavItem(
                            label: labels[i],
                            badge: i < badges.length ? badges[i] : 0,
                            icon: items[i],
                            area: areas[i],
                            selected: i == currentIndex,
                            onTap: () => onSelect(i),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    this.badge = 0,
    required this.icon,
    required this.area,
    required this.selected,
    required this.onTap,
  });

  final String label;

  /// Unread messages behind this tab; 0 shows no count.
  final int badge;
  final WeGotPetsGlyph icon;
  final AppArea area;
  final bool selected;
  final VoidCallback onTap;

  /// The icon slot the pill glides between; the row's pill is drawn at
  /// [topPadding] from the top of each item.
  static const pillWidth = 52.0;
  static const pillHeight = 30.0;
  static const topPadding = 4.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: badge > 0 ? context.l10n.navNewCount(label, badge) : label,
      excludeSemantics: badge > 0,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: topPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The icon's slot; the pill behind it belongs to the row.
                SizedBox(
                  width: pillWidth,
                  height: pillHeight,
                  child: Center(
                    child: _Nudge(
                      // A new key when the tab becomes selected, so the
                      // nudge plays once on arrival and not on rebuilds.
                      key: ValueKey(selected),
                      play: selected,
                      child: _Badged(
                        count: badge,
                        child: WeGotPetsIcon(
                          icon,
                          size: 22,
                          color: selected ? AppColors.ink : area.deep,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                // Shrinks a little rather than cut a word short when the
                // text is large or the phone narrow.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.navLabel.copyWith(
                        color: selected ? AppColors.ink : AppColors.brown,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w700,
                      ),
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

/// The tabs' counts, from [sources] (null: none), listened to on the
/// provider container rather than watched: a widget's watch pauses while a
/// full-screen page covers the bar, and its provider would then refresh in
/// the middle of the next build.
class _Badges extends StatefulWidget {
  const _Badges({required this.sources, required this.builder});

  final List<ProviderListenable<int>?> sources;
  final Widget Function(List<int> counts) builder;

  @override
  State<_Badges> createState() => _BadgesState();
}

class _BadgesState extends State<_Badges> {
  final _subscriptions = <ProviderSubscription<int>>[];
  var _counts = <int>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subscriptions.isEmpty) _listen();
  }

  @override
  void didUpdateWidget(_Badges oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_same(oldWidget.sources, widget.sources)) _listen();
  }

  static bool _same(List<Object?> a, List<Object?> b) =>
      a.length == b.length &&
      [
        for (var i = 0; i < a.length; i++) identical(a[i], b[i]),
      ].every((s) => s);

  void _listen() {
    _close();
    final container = ProviderScope.containerOf(context, listen: false);
    _counts = List.filled(widget.sources.length, 0);
    for (final (i, source) in widget.sources.indexed) {
      if (source == null) continue;
      final subscription = container.listen<int>(source, (_, count) {
        if (mounted && _counts[i] != count) {
          setState(() => _counts[i] = count);
        }
      }, onError: (_, _) {});
      _counts[i] = subscription.read();
      _subscriptions.add(subscription);
    }
  }

  void _close() {
    for (final subscription in _subscriptions) {
      subscription.close();
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_counts);
}

/// [child] with a small coral count at its top end corner ("9+" above
/// nine), or just [child] when [count] is 0.
class _Badged extends StatelessWidget {
  const _Badged({required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -6,
          end: -12,
          child: Container(
            key: AppBottomNav.badgeKey,
            constraints: const BoxConstraints(minWidth: 18),
            height: 18,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: const ShapeDecoration(
              color: AppColors.coralDark,
              shape: StadiumBorder(
                side: BorderSide(color: AppColors.white, width: 1.5),
              ),
            ),
            child: Text(
              count > 9 ? '9+' : '$count',
              maxLines: 1,
              textDirection: TextDirection.ltr,
              style: AppText.navLabel.copyWith(
                color: AppColors.white,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Scales its child up to 108% and back once, when [play] is true.
class _Nudge extends StatelessWidget {
  const _Nudge({super.key, required this.play, required this.child});

  final bool play;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!play) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, AppMotion.base),
      curve: Curves.easeOut,
      child: child,
      builder: (context, t, child) => Transform.scale(
        scale: 1 + 0.08 * math.sin(math.pi * t),
        child: child,
      ),
    );
  }
}
