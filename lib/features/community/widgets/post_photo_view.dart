import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../../../presentation/decode_width.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../services/community/data/community_models.dart';

/// The picture of a post or a chat message: the whole 4:3 frame, clipped
/// to an 18 px rounded rectangle (never an oval), whatever its source. With
/// [aspectRatio] `null` it takes its own shape (the full screen photo
/// viewer, with [fit] `BoxFit.contain`).
class PostPhotoView extends StatelessWidget {
  const PostPhotoView({
    super.key,
    required this.photo,
    this.aspectRatio = 4 / 3,
    this.fit = BoxFit.cover,
    this.rounded = true,
  });

  final PostPhoto photo;
  final double? aspectRatio;
  final BoxFit fit;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: context.communityL10n.photoLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          rounded ? AppSpacing.fieldRadius : 0,
        ),
        child: _shaped(context, switch (photo) {
          AssetPostPhoto(:final asset) => Image.asset(
            asset,
            fit: fit,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stack) => const _PhotoFallback(),
          ),
          PlaceholderPostPhoto(:final color, :final icon) => ColoredBox(
            color: color,
            child: Center(
              child: AppIcon(
                icon,
                size: 72,
                color: AppColors.ink.withValues(alpha: 0.55),
              ),
            ),
          ),
          MemoryPostPhoto(:final bytes) => Image.memory(
            bytes,
            fit: fit,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stack) => const _PhotoFallback(),
          ),
          final RemotePostPhoto remote => LayoutBuilder(
            builder: (context, constraints) =>
                // A card downloads the small copy; the full screen viewer,
                // and a card whose small copy is gone, the full one.
                switch (aspectRatio == null ? null : remote.small) {
                  null => _remote(
                    context,
                    remote,
                    constraints.maxWidth,
                    orElse: const _PhotoFallback(),
                  ),
                  final small => _remote(
                    context,
                    small,
                    constraints.maxWidth,
                    orElse: _remote(
                      context,
                      remote,
                      constraints.maxWidth,
                      orElse: const _PhotoFallback(),
                    ),
                  ),
                },
          ),
        }),
      ),
    );
  }

  Widget _remote(
    BuildContext context,
    RemotePostPhoto photo,
    double width, {
    required Widget orElse,
  }) => CachedNetworkImage(
    imageUrl: photo.url,
    cacheKey: photo.cacheKey,
    fit: fit,
    // In a card or a chat tile the picture is decoded at the size it is
    // shown, not at its 1280 px; the full screen viewer keeps every pixel
    // for zooming.
    memCacheWidth: aspectRatio == null ? null : decodeWidth(context, width),
    placeholder: (context, url) => const _PhotoFallback(loading: true),
    errorWidget: (context, url, error) => orElse,
  );

  Widget _shaped(BuildContext context, Widget child) => aspectRatio == null
      ? child
      // The frame is filled behind the picture, so one with see-through
      // edges (a round cut-out) still shows as the whole rounded 4:3
      // frame, not as a shape of its own.
      : AspectRatio(
          aspectRatio: aspectRatio!,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: child,
          ),
        );
}

/// Shown while a picture loads and when it cannot be shown.
class _PhotoFallback extends StatelessWidget {
  const _PhotoFallback({this.loading = false});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Center(
        child: AppIcon(
          loading ? Icons.image_rounded : Icons.broken_image_rounded,
          size: 48,
          color: AppColors.brown.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
