import 'package:flutter/widgets.dart';

/// The width in physical pixels to decode a network picture at when it is
/// shown [logicalWidth] wide, for `memCacheWidth`: a 1280 px photo in a
/// 360 px card then holds a card's worth of memory, not a photo's. `null`
/// (decode as is) when the width is unbounded.
int? decodeWidth(BuildContext context, double logicalWidth) {
  if (!logicalWidth.isFinite || logicalWidth <= 0) return null;
  return (logicalWidth * MediaQuery.devicePixelRatioOf(context)).ceil();
}
