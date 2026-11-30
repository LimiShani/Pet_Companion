import 'package:material_ui/material_ui.dart';

import 'wegotpets_icon.dart';

/// Draws [icon] like an [Icon], in the line style of the WeGotPets brand pack
/// when the pack has a matching icon ([glyphFor]), and as the Material icon
/// otherwise. Use it wherever an [Icon] would go: the app's icons then
/// follow the brand from this one table.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  /// As on [Icon]: the direction that decides whether an icon that follows
  /// the text direction (a chevron) is mirrored. Defaults to the ambient one.
  final TextDirection? textDirection;

  /// The Material icons the brand pack draws instead.
  static final Map<IconData, WeGotPetsGlyph> _glyphs = {
    Icons.home_rounded: WeGotPetsGlyph.home,
    Icons.home_outlined: WeGotPetsGlyph.home,
    Icons.add_rounded: WeGotPetsGlyph.add,
    Icons.close_rounded: WeGotPetsGlyph.close,
    Icons.check_rounded: WeGotPetsGlyph.check,
    Icons.chevron_right_rounded: WeGotPetsGlyph.chevronRight,
    Icons.edit_rounded: WeGotPetsGlyph.edit,
    Icons.search_rounded: WeGotPetsGlyph.search,
    Icons.ios_share_rounded: WeGotPetsGlyph.share,
    Icons.settings_rounded: WeGotPetsGlyph.settings,
    Icons.logout_rounded: WeGotPetsGlyph.logout,
    Icons.menu_rounded: WeGotPetsGlyph.menu,
    Icons.pets_rounded: WeGotPetsGlyph.pet,
    Icons.event_rounded: WeGotPetsGlyph.calendar,
    Icons.calendar_today_rounded: WeGotPetsGlyph.calendar,
    Icons.calendar_month_rounded: WeGotPetsGlyph.calendar,
    Icons.restaurant_rounded: WeGotPetsGlyph.food,
    Icons.vaccines_rounded: WeGotPetsGlyph.vaccine,
    Icons.directions_walk_rounded: WeGotPetsGlyph.walk,
    Icons.water_drop_rounded: WeGotPetsGlyph.water,
    Icons.local_drink_rounded: WeGotPetsGlyph.water,
    Icons.monitor_weight_rounded: WeGotPetsGlyph.weight,
    Icons.description_rounded: WeGotPetsGlyph.document,
    Icons.image_rounded: WeGotPetsGlyph.gallery,
    Icons.photo_library_rounded: WeGotPetsGlyph.gallery,
    Icons.place_rounded: WeGotPetsGlyph.location,
    Icons.chat_bubble_rounded: WeGotPetsGlyph.message,
    Icons.chat_bubble_outline_rounded: WeGotPetsGlyph.message,
    Icons.forum_rounded: WeGotPetsGlyph.community,
    Icons.people_rounded: WeGotPetsGlyph.community,
    Icons.people_outline_rounded: WeGotPetsGlyph.community,
    Icons.person_rounded: WeGotPetsGlyph.profile,
    Icons.storefront_rounded: WeGotPetsGlyph.shop,
    Icons.shopping_bag_rounded: WeGotPetsGlyph.shop,
    Icons.shopping_bag_outlined: WeGotPetsGlyph.shop,
    Icons.medical_services_rounded: WeGotPetsGlyph.health,
    Icons.monitor_heart_rounded: WeGotPetsGlyph.health,
    Icons.monitor_heart_outlined: WeGotPetsGlyph.health,
    Icons.emergency_rounded: WeGotPetsGlyph.emergency,
    Icons.local_hospital_rounded: WeGotPetsGlyph.emergency,
    Icons.warning_amber_rounded: WeGotPetsGlyph.emergency,
  };

  /// The brand-pack icon drawn for [icon], or null when it has none.
  static WeGotPetsGlyph? glyphFor(IconData? icon) => _glyphs[icon];

  @override
  Widget build(BuildContext context) {
    final glyph = glyphFor(icon);
    if (glyph == null) {
      return Icon(
        icon,
        size: size,
        color: color,
        semanticLabel: semanticLabel,
        textDirection: textDirection,
      );
    }
    final direction = textDirection ?? Directionality.maybeOf(context);
    final drawn = WeGotPetsIcon(
      glyph,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
    );
    return icon!.matchTextDirection && direction == TextDirection.rtl
        ? Transform.flip(flipX: true, child: drawn)
        : drawn;
  }
}
