import 'package:material_ui/material_ui.dart';

import '../../../presentation/health_widgets.dart';
import '../../../theme/app_theme.dart';

/// The buttons that answer a card of the Schedule: smaller than a page's
/// main button, with a full tap target.
ButtonStyle smallFilledButton() => FilledButton.styleFrom(
  minimumSize: const Size(kHealthTapTarget, kHealthTapTarget),
  padding: const EdgeInsets.symmetric(horizontal: 16),
  textStyle: AppText.button(14),
);

ButtonStyle smallOutlinedButton() => OutlinedButton.styleFrom(
  minimumSize: const Size(kHealthTapTarget, kHealthTapTarget),
  padding: const EdgeInsets.symmetric(horizontal: 16),
  textStyle: AppText.button(14),
);
