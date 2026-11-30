import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';
import '../../widgets/brand.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/app_version_label.dart';

/// Shown while the previous session is being restored: the breathing mark
/// with the app's name under it.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.coral,
      body: Stack(
        children: [
          Center(
            child: Semantics(
              label: 'WeGotPets',
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppLoader(size: 112, tone: BrandTone.white),
                    SizedBox(height: 20),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: WeGotPetsWordmark(
                        height: 30,
                        tone: BrandTone.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Which build this is, for testers.
          const PositionedDirectional(
            start: 24,
            end: 24,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: AppVersionLabel(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }
}
