import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/brand.dart';
import '../../widgets/app_loader.dart';

/// Shown while the previous session is being restored: the breathing mark
/// with the app's name under it.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.coral,
      body: Center(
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
                  child: WeGotPetsWordmark(height: 30, tone: BrandTone.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
