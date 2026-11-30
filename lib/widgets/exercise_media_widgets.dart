import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../models/models.dart';
import '../services/config.dart';
import '../services/exercise_image_cache.dart';
import '../theme/app_theme.dart';

typedef ExerciseImageBuilder = Widget Function(
  BuildContext context,
  String url,
  BoxFit fit,
);

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

/// Compact icon button placed on an exercise card when the exercise has photos.
/// Tapping opens [ExerciseImageGallery] as a popup (with a Maximize toggle to
/// expand to full screen) without triggering the card's completion toggle.
class ExerciseViewButton extends StatelessWidget {
  final String exerciseName;
  final List<ExerciseMedia> images;
  final ExerciseImageBuilder? imageBuilder;

  const ExerciseViewButton({
    super.key,
    required this.exerciseName,
    required this.images,
    this.imageBuilder,
  });

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final resolvedUrls = <String>[];
    for (final img in images) {
      final resolved = AppConfig.apiMediaUrl(img.url);
      if (resolved != null && resolved.isNotEmpty) {
        resolvedUrls.add(resolved);
      }
    }
    if (resolvedUrls.isEmpty) return const SizedBox.shrink();

    return Tooltip(
      message: 'View exercise',
      child: Material(
        color: AppColors.primarySoft,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            ExerciseImageGallery.open(
              context,
              exerciseName: exerciseName,
              imageUrls: resolvedUrls,
              initialIndex: 0,
              imageBuilder: imageBuilder,
            );
          },
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              Icons.visibility_outlined,
              size: 17,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal thumbnail strip (up to 3 thumbnails with a "+n" overlay when more
/// exist) for an exercise's photos. Tapping any thumbnail opens
/// [ExerciseImageGallery] as a popup starting at that photo, with an option to
/// maximize to full screen.
class ExerciseThumbnailStrip extends StatelessWidget {
  final String exerciseName;
  final List<ExerciseMedia> images;
  final ExerciseImageBuilder? imageBuilder;

  const ExerciseThumbnailStrip({
    super.key,
    required this.exerciseName,
    required this.images,
    this.imageBuilder,
  });

  static const int _maxVisible = 3;

  @override
  Widget build(BuildContext context) {
    final resolvedUrls = <String>[];
    for (final img in images) {
      final resolved = AppConfig.apiMediaUrl(img.url);
      if (resolved != null && resolved.isNotEmpty) {
        resolvedUrls.add(resolved);
      }
    }
    if (resolvedUrls.isEmpty) return const SizedBox.shrink();

    final visibleCount =
        resolvedUrls.length > _maxVisible ? _maxVisible : resolvedUrls.length;
    final extraCount = resolvedUrls.length - _maxVisible;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(visibleCount, (index) {
        final isOverflowTile = index == _maxVisible - 1 && extraCount > 0;
        final url = resolvedUrls[index];

        return Padding(
          padding: EdgeInsets.only(right: index == visibleCount - 1 ? 0 : 8),
          child: Semantics(
            button: true,
            label: isOverflowTile
                ? 'View $extraCount more photos for $exerciseName'
                : 'View photo ${index + 1} of ${resolvedUrls.length} for $exerciseName',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                ExerciseImageGallery.open(
                  context,
                  exerciseName: exerciseName,
                  imageUrls: resolvedUrls,
                  initialIndex: index,
                  imageBuilder: imageBuilder,
                );
              },
              child: Container(
                width: 68,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildImage(context, url, BoxFit.cover),
                    if (isOverflowTile)
                      Container(
                        color: Colors.black.withValues(alpha: 0.56),
                        alignment: Alignment.center,
                        child: Text(
                          '+$extraCount',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildImage(BuildContext context, String url, BoxFit fit) {
    if (imageBuilder != null) {
      return imageBuilder!(context, url, fit);
    }
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: ExerciseImageCacheManager.instance,
      fit: fit,
      memCacheWidth: 204,
      fadeInDuration: const Duration(milliseconds: 100),
      fadeOutDuration: const Duration(milliseconds: 60),
      placeholder: (_, _) => Center(
        child: Icon(
          Icons.image_outlined,
          size: 18,
          color: AppColors.textFaint,
        ),
      ),
      errorWidget: (_, _, _) => Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 20,
          color: AppColors.textFaint,
        ),
      ),
    );
  }
}

/// Tappable link chips for an exercise's external references (videos, guides).
class ExerciseLinkChips extends StatelessWidget {
  final List<ExerciseMedia> links;
  final ExternalUrlLauncher? urlLauncher;

  const ExerciseLinkChips({
    super.key,
    required this.links,
    this.urlLauncher,
  });

  bool _isVideoHost(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return host.contains('youtube.com') ||
        host == 'youtu.be' ||
        host.endsWith('.youtu.be') ||
        host.contains('vimeo.com');
  }

  Future<void> _openLink(BuildContext context, ExerciseMedia link) async {
    HapticFeedback.selectionClick();
    if (urlLauncher == null) {
      final ytId = YoutubePlayerController.convertUrlToId(link.url);
      if (ytId != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(ytId)) {
        await InAppYoutubeDialog.show(context, ytId, link.displayLabel);
        return;
      }
    }
    final uri = Uri.tryParse(link.url);
    bool launched = false;
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      try {
        final launcher = urlLauncher ??
            (Uri target) => launchUrl(
                  target,
                  mode: LaunchMode.externalApplication,
                );
        launched = await launcher(uri);
      } catch (_) {
        launched = false;
      }
    }

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text("Couldn't open ${link.displayLabel}."),
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    if (links.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: links.map((link) {
        final isVideo = _isVideoHost(link.url);
        return Material(
          color: AppColors.surfaceAlt,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            side: BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openLink(context, link),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 210),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isVideo
                          ? Icons.play_circle_outline_rounded
                          : Icons.link_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        link.displayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 11,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Plays a YouTube video inside the app (no redirect to the YouTube app).
class InAppYoutubeDialog extends StatefulWidget {
  final String videoId;
  final String title;
  const InAppYoutubeDialog({super.key, required this.videoId, required this.title});

  static Future<void> show(BuildContext context, String videoId, String title) {
    return showDialog<void>(
      context: context,
      builder: (_) => InAppYoutubeDialog(videoId: videoId, title: title),
    );
  }

  @override
  State<InAppYoutubeDialog> createState() => _InAppYoutubeDialogState();
}

class _InAppYoutubeDialogState extends State<InAppYoutubeDialog> {
  late final YoutubePlayerController _ctrl = YoutubePlayerController.fromVideoId(
    videoId: widget.videoId,
    autoPlay: true,
    params: const YoutubePlayerParams(
      showFullscreenButton: true,
      strictRelatedVideos: true,
    ),
  );

  @override
  void dispose() {
    _ctrl.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      backgroundColor: AppColors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          YoutubePlayer(controller: _ctrl, aspectRatio: 16 / 9),
        ],
      ),
    );
  }
}

/// Swipeable, pinch-to-zoom exercise photo gallery that opens as a popup dialog
/// first and lets the user maximize into full-screen mode (and restore back).
class ExerciseImageGallery extends StatefulWidget {
  final String exerciseName;
  final List<String> imageUrls;
  final int initialIndex;
  final ExerciseImageBuilder? imageBuilder;

  const ExerciseImageGallery({
    super.key,
    required this.exerciseName,
    required this.imageUrls,
    this.initialIndex = 0,
    this.imageBuilder,
  });

  static Future<void> open(
    BuildContext context, {
    required String exerciseName,
    required List<String> imageUrls,
    int initialIndex = 0,
    ExerciseImageBuilder? imageBuilder,
  }) {
    if (imageUrls.isEmpty) return Future.value();
    final safeIndex = initialIndex.clamp(0, imageUrls.length - 1);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close photo viewer',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => ExerciseImageGallery(
        exerciseName: exerciseName,
        imageUrls: imageUrls,
        initialIndex: safeIndex,
        imageBuilder: imageBuilder,
      ),
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<ExerciseImageGallery> createState() => _ExerciseImageGalleryState();
}

class _ExerciseImageGalleryState extends State<ExerciseImageGallery> {
  late PageController _pageController;
  late int _currentIndex;
  bool _isZoomed = false;
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.imageUrls.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _toggleMaximize() {
    HapticFeedback.selectionClick();
    final oldController = _pageController;
    _pageController = PageController(initialPage: _currentIndex);
    setState(() {
      _isMaximized = !_isMaximized;
      _isZoomed = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => oldController.dispose());
  }

  Widget _buildPager() {
    return PageView.builder(
      controller: _pageController,
      physics: _isZoomed
          ? const NeverScrollableScrollPhysics()
          : const PageScrollPhysics(),
      itemCount: widget.imageUrls.length,
      onPageChanged: (index) {
        setState(() {
          _currentIndex = index;
          _isZoomed = false;
        });
      },
      itemBuilder: (context, index) {
        return _ZoomableGalleryPage(
          key: ValueKey('page_${index}_${_isMaximized ? 'full' : 'pop'}'),
          url: widget.imageUrls[index],
          imageBuilder: widget.imageBuilder,
          onZoomChanged: (zoomed) {
            if (zoomed != _isZoomed && mounted) {
              setState(() => _isZoomed = zoomed);
            }
          },
        );
      },
    );
  }

  Widget _buildDotIndicators({required bool darkSurface}) {
    final total = widget.imageUrls.length;
    if (total <= 1) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(total, (idx) {
        final active = idx == _currentIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: darkSurface
                ? (active ? Colors.white : Colors.white.withValues(alpha: 0.4))
                : (active ? AppColors.primary : AppColors.border),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _isMaximized ? _buildFullScreen(context) : _buildPopup(context);
  }

  Widget _buildPopup(BuildContext context) {
    Theme.of(context);
    final total = widget.imageUrls.length;
    final screenHeight = MediaQuery.of(context).size.height;
    final imageStageHeight = (screenHeight * 0.42).clamp(240.0, 360.0);

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              elevation: 16,
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Popup header: exercise name, counter, Maximize & Close buttons
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.exerciseName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              if (total > 1)
                                Text(
                                  '${_currentIndex + 1} / $total',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.open_in_full_rounded,
                            size: 20,
                            color: AppColors.text,
                          ),
                          tooltip: 'Maximize',
                          onPressed: _toggleMaximize,
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 22,
                            color: AppColors.textMuted,
                          ),
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),

                  // Swipeable, pinch-zoomable photo stage
                  Container(
                    height: imageStageHeight,
                    color: const Color(0xFF0E1117),
                    child: _buildPager(),
                  ),

                  // Footer with dot indicators + quick Maximize hint
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
                    child: Row(
                      children: [
                        if (total > 1)
                          _buildDotIndicators(darkSurface: false)
                        else
                          Text(
                            'Pinch to zoom',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _toggleMaximize,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.open_in_full_rounded, size: 14),
                          label: const Text(
                            'Full screen',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullScreen(BuildContext context) {
    final total = widget.imageUrls.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          _buildPager(),

          // Top bar with exercise title, counter, Minimize & Close buttons
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.72),
                    Colors.black.withValues(alpha: 0.0),
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.exerciseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            if (total > 1)
                              Text(
                                '${_currentIndex + 1} / $total',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xCCFFFFFF),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          icon: const Icon(
                            Icons.close_fullscreen_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          tooltip: 'Minimize',
                          onPressed: _toggleMaximize,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Bottom dot indicators
          if (total > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: _buildDotIndicators(darkSurface: true),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoomableGalleryPage extends StatefulWidget {
  final String url;
  final ExerciseImageBuilder? imageBuilder;
  final ValueChanged<bool> onZoomChanged;

  const _ZoomableGalleryPage({
    super.key,
    required this.url,
    required this.onZoomChanged,
    this.imageBuilder,
  });

  @override
  State<_ZoomableGalleryPage> createState() => _ZoomableGalleryPageState();
}

class _ZoomableGalleryPageState extends State<_ZoomableGalleryPage> {
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  double _startScale = 1.0;
  Offset _startOffset = Offset.zero;
  Offset _startFocalPoint = Offset.zero;
  Size _viewportSize = Size.zero;

  static const double _minScale = 1.0;
  static const double _maxScale = 4.0;
  static const double _doubleTapScale = 2.4;

  bool get _isZoomed => _scale > 1.02;

  Offset _clampOffset(Offset raw, double scale) {
    if (scale <= 1.0 || _viewportSize.isEmpty) return Offset.zero;
    final maxX = (_viewportSize.width * (scale - 1.0)) / 2.0;
    final maxY = (_viewportSize.height * (scale - 1.0)) / 2.0;
    return Offset(
      raw.dx.clamp(-maxX, maxX),
      raw.dy.clamp(-maxY, maxY),
    );
  }

  void _updateTransform(double scale, Offset offset) {
    final wasZoomed = _isZoomed;
    final nextScale = scale.clamp(_minScale, _maxScale);
    final nextOffset = _clampOffset(offset, nextScale);
    setState(() {
      _scale = nextScale;
      _offset = nextOffset;
    });
    final nowZoomed = _isZoomed;
    if (nowZoomed != wasZoomed) {
      widget.onZoomChanged(nowZoomed);
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _startScale = _scale;
    _startOffset = _offset;
    _startFocalPoint = details.localFocalPoint;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final nextScale = (_startScale * details.scale).clamp(_minScale, _maxScale);
    final center = Offset(_viewportSize.width / 2.0, _viewportSize.height / 2.0);
    final focalStart = _startFocalPoint - center;
    final focalNow = details.localFocalPoint - center;
    final imagePoint = (focalStart - _startOffset) / _startScale;
    final rawOffset = focalNow - imagePoint * nextScale;
    _updateTransform(nextScale, rawOffset);
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    if (_scale <= 1.02) {
      _updateTransform(1.0, Offset.zero);
    }
  }

  void _handleDoubleTap() {
    if (_isZoomed) {
      _updateTransform(1.0, Offset.zero);
    } else {
      _updateTransform(_doubleTapScale, Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageWidget = widget.imageBuilder != null
        ? widget.imageBuilder!(context, widget.url, BoxFit.contain)
        : CachedNetworkImage(
            imageUrl: widget.url,
            cacheManager: ExerciseImageCacheManager.instance,
            fit: BoxFit.contain,
            fadeInDuration: Duration.zero,
            fadeOutDuration: Duration.zero,
            placeholder: (_, _) => const Center(
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2.5,
              ),
            ),
            errorWidget: (_, _, _) => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 44,
                    color: Color(0x99FFFFFF),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Could not load photo',
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xBBFFFFFF),
                    ),
                  ),
                ],
              ),
            ),
          );

    final matrix = Matrix4.translationValues(_offset.dx, _offset.dy, 0)
      ..multiply(Matrix4.diagonal3Values(_scale, _scale, 1.0));

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportSize = constraints.biggest;
        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            _GalleryScaleGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                    _GalleryScaleGestureRecognizer>(
              () => _GalleryScaleGestureRecognizer(isZoomed: () => _isZoomed),
              (_GalleryScaleGestureRecognizer instance) {
                instance
                  ..onStart = _handleScaleStart
                  ..onUpdate = _handleScaleUpdate
                  ..onEnd = _handleScaleEnd;
              },
            ),
            DoubleTapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                    DoubleTapGestureRecognizer>(
              () => DoubleTapGestureRecognizer(),
              (DoubleTapGestureRecognizer instance) {
                instance.onDoubleTap = _handleDoubleTap;
              },
            ),
          },
          child: ClipRect(
            child: Transform(
              alignment: Alignment.center,
              transform: matrix,
              child: SizedBox.expand(
                child: Center(child: imageWidget),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A [ScaleGestureRecognizer] that yields single-finger drags to an enclosing
/// [PageView] while at 1x zoom, while still accepting 2-finger pinch gestures
/// immediately and full panning/zooming once zoomed in.
class _GalleryScaleGestureRecognizer extends ScaleGestureRecognizer {
  final bool Function() isZoomed;
  final Set<int> _activePointers = <int>{};
  Offset? _firstDownPos;

  _GalleryScaleGestureRecognizer({required this.isZoomed});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _activePointers.add(event.pointer);
    if (_activePointers.length == 1) {
      _firstDownPos = event.position;
    }
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _activePointers.remove(event.pointer);
      if (_activePointers.isEmpty) {
        _firstDownPos = null;
      }
    } else if (event is PointerMoveEvent &&
        !isZoomed() &&
        _activePointers.length == 1 &&
        _firstDownPos != null) {
      if ((event.position - _firstDownPos!).distance > 8.0) {
        resolve(GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _activePointers.clear();
    _firstDownPos = null;
    super.didStopTrackingLastPointer(pointer);
  }
}
