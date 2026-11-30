import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Which colouring of the WeGotPets logo to draw: the full brand colours for
/// light backgrounds, or all white for coral, sage and photos.
enum BrandTone { color, white }

/// The WeGotPets paw-and-loop symbol, from the brand pack in assets/brand.
///
/// Decorative: the caller announces the app's name. Like every part of the
/// logo it is never mirrored on a right-to-left screen.
class WeGotPetsMark extends StatelessWidget {
  const WeGotPetsMark({super.key, this.size = 24, this.tone = BrandTone.color});

  final double size;
  final BrandTone tone;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/brand/wegotpets-mark-${tone.name}.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}

/// The "WeGotPets" lettering, from the brand pack. It is the lettering
/// alone: callers set [WeGotPetsMark] beside it where the logo needs both.
///
/// The name stays in Latin letters in every language, so there is one
/// wordmark for English and Hebrew screens alike. Decorative, as
/// [WeGotPetsMark].
class WeGotPetsWordmark extends StatelessWidget {
  const WeGotPetsWordmark({
    super.key,
    this.height = 24,
    this.tone = BrandTone.color,
  });

  /// Width over height of the artwork (its viewBox is 903 x 143).
  static const aspectRatio = 903 / 143;

  final double height;
  final BrandTone tone;

  double get width => height * aspectRatio;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/brand/wegotpets-wordmark-en-${tone.name}.svg',
      width: width,
      height: height,
      excludeFromSemantics: true,
    );
  }
}
