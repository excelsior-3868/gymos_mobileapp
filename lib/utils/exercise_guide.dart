import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../models/models.dart';
import '../services/config.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_components.dart';

class ExerciseGuideInfo {
  final String muscleGroup;
  final IconData icon;
  final Color color;
  final Color softBg;
  final List<String> formCues;
  final String tempoHint;

  const ExerciseGuideInfo({
    required this.muscleGroup,
    required this.icon,
    required this.color,
    required this.softBg,
    required this.formCues,
    required this.tempoHint,
  });
}

/// Fallback YouTube tutorials, used only when an exercise has no YouTube link
/// from the backend. Keys are matched as substrings of the lowercase exercise
/// name; the first (most specific) match wins. IDs are 11-char YouTube video IDs.
const Map<String, String> kFallbackYoutubeIds = {
  'incline dumbbell press': '5iACxPVXKGg',
  'incline dumbbell bench': '5iACxPVXKGg',
  'dumbbell shoulder press': '0FuzhFsGgSI',
  'lateral raise': 'Y29xKcze8Ik',
};

class ExerciseGuide {
  /// Resolves the target muscle group, color accent, and beginner form cues for [ex].
  static ExerciseGuideInfo resolve(RoutineExercise ex) {
    final explicit = ex.muscleGroup?.trim() ?? '';
    final hay = '${explicit.toLowerCase()} ${ex.name.toLowerCase()}';

    if (_matches(hay, ['chest', 'bench', 'push-up', 'pushup', 'pec', 'fly', 'dips'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Chest',
        icon: Icons.shield_outlined,
        color: Color(0xFFE03131),
        softBg: Color(0xFFFFE3E3),
        tempoHint: '2s lower · 1s pause · 1s press',
        formCues: [
          'Keep shoulder blades pinched back and feet planted firmly.',
          'Lower under control through a full, comfortable stretch.',
          'Exhale as you press up without flaring elbows past 75°.',
        ],
      );
    }
    if (_matches(hay, ['quad', 'squat', 'leg press', 'leg extension', 'lunge', 'goblet', 'split squat'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Quads',
        icon: Icons.directions_run_rounded,
        color: Color(0xFF0CA678),
        softBg: Color(0xFFD3F9D8),
        tempoHint: '3s descent · 1s drive up',
        formCues: [
          'Brace your core and keep your chest proud before descending.',
          'Track knees in line with your toes throughout the rep.',
          'Drive evenly through mid-foot and heels to stand tall.',
        ],
      );
    }
    if (_matches(hay, ['hamstring', 'glute', 'deadlift', 'rdl', 'romanian', 'leg curl', 'hip thrust', 'bridge'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Glutes & Hamstrings',
        icon: Icons.bolt_rounded,
        color: Color(0xFFD9480F),
        softBg: Color(0xFFFFE8CC),
        tempoHint: '3s hip hinge · 1s squeeze',
        formCues: [
          'Hinge from the hips while maintaining a neutral, flat spine.',
          'Keep the bar or dumbbells close to your legs on the way down.',
          'Squeeze glutes at lockout without hyperextending your lower back.',
        ],
      );
    }
    if (_matches(hay, ['shoulder', 'deltoid', 'delt', 'overhead', 'military', 'lateral raise', 'side raise', 'rear delt', 'arnold', 'front raise'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Shoulders',
        icon: Icons.keyboard_double_arrow_up_rounded,
        color: Color(0xFF7048E8),
        softBg: Color(0xFFE5DBFF),
        tempoHint: '1s lift · 2s controlled lower',
        formCues: [
          'Keep ribs down and core braced so your lower back stays neutral.',
          'Lead with elbows on raises and avoid swinging momentum.',
          'Lower the weight slowly to keep tension on the deltoids.',
        ],
      );
    }
    if (_matches(hay, ['back', 'lats', 'lat pulldown', 'row', 'pull-up', 'pullup', 'pulldown', 'chin-up', 'face pull', 'shrug'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Back',
        icon: Icons.open_with_rounded,
        color: Color(0xFF1971C2),
        softBg: Color(0xFFD0EBFF),
        tempoHint: '1s pull · 1s squeeze · 2s return',
        formCues: [
          'Initiate the pull by driving your elbows back, not shrugging.',
          'Pause briefly at peak contraction and feel the lats/mid-back engage.',
          'Control the eccentric return for a full lat stretch.',
        ],
      );
    }
    if (_matches(hay, ['bicep', 'curl', 'hammer', 'preacher'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Biceps',
        icon: Icons.fitness_center_rounded,
        color: Color(0xFF0891B2),
        softBg: Color(0xFFCFFAFE),
        tempoHint: '1s curl · 1s squeeze · 2s lower',
        formCues: [
          'Pin upper arms to your sides so elbows don’t drift forward.',
          'Squeeze biceps at the top without swinging your torso.',
          'Extend arms fully at the bottom of every rep.',
        ],
      );
    }
    if (_matches(hay, ['tricep', 'pushdown', 'skull', 'extension', 'kickback', 'close-grip'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Triceps',
        icon: Icons.fitness_center_rounded,
        color: Color(0xFF9C36B5),
        softBg: Color(0xFFF3D9FA),
        tempoHint: '1s extend · 1s lockout · 2s return',
        formCues: [
          'Keep elbows tucked and stationary as hinges.',
          'Extend all the way to a controlled triceps lockout.',
          'Resist the weight smoothly on the way back up.',
        ],
      );
    }
    if (_matches(hay, ['calf', 'calves'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Calves',
        icon: Icons.trending_up_rounded,
        color: Color(0xFF0CA678),
        softBg: Color(0xFFD3F9D8),
        tempoHint: '1s rise · 2s pause · 2s stretch',
        formCues: [
          'Pause at the bottom for a deep Achilles/calf stretch.',
          'Rise all the way onto the balls of your feet and hold 1–2s.',
          'Avoid bouncing out of the bottom position.',
        ],
      );
    }
    if (_matches(hay, ['core', 'abs', 'abdominal', 'plank', 'crunch', 'leg raise', 'russian twist', 'sit-up'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Core',
        icon: Icons.center_focus_strong_outlined,
        color: Color(0xFFE67700),
        softBg: Color(0xFFFFF3BF),
        tempoHint: 'Controlled breathing · full brace',
        formCues: [
          'Draw your ribs toward your pelvis to engage deep abs.',
          'Exhale forcefully during the peak contraction.',
          'Move deliberately without pulling on your neck.',
        ],
      );
    }
    if (_matches(hay, ['cardio', 'treadmill', 'bike', 'cycling', 'HIIT', 'burpee', 'rope', 'rower'])) {
      return const ExerciseGuideInfo(
        muscleGroup: 'Cardio',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE03131),
        softBg: Color(0xFFFFE3E3),
        tempoHint: 'Steady rhythm · nasal/controlled breathing',
        formCues: [
          'Maintain tall posture and relaxed shoulders.',
          'Pace yourself steadily so form stays crisp till the final set.',
          'Hydrate between intervals.',
        ],
      );
    }

    return ExerciseGuideInfo(
      muscleGroup: explicit.isNotEmpty ? explicit : 'Full Body',
      icon: Icons.fitness_center_rounded,
      color: const Color(0xFF0057A3),
      softBg: const Color(0xFFE6F0FA),
      tempoHint: '2s eccentric · 1s concentric',
      formCues: const [
        'Warm up with a lighter set first to groove the movement pattern.',
        'Keep your core braced and move through a pain-free range of motion.',
        'Control every rep rather than relying on momentum.',
      ],
    );
  }

  static bool _matches(String hay, List<String> keywords) {
    for (final k in keywords) {
      if (hay.contains(k.toLowerCase())) return true;
    }
    return false;
  }
}

class ExerciseDemoSheet extends StatefulWidget {
  final RoutineExercise exercise;
  final ExerciseGuideInfo guide;

  const ExerciseDemoSheet({
    super.key,
    required this.exercise,
    required this.guide,
  });

  static Future<void> show(BuildContext context, RoutineExercise exercise) {
    HapticFeedback.selectionClick();
    final guide = ExerciseGuide.resolve(exercise);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (_) => ExerciseDemoSheet(exercise: exercise, guide: guide),
    );
  }

  @override
  State<ExerciseDemoSheet> createState() => _ExerciseDemoSheetState();
}

class _ExerciseDemoSheetState extends State<ExerciseDemoSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  YoutubePlayerController? _ytCtrl;
  String? _ytId;

  String? _youtubeId() {
    final candidates = <String?>[
      widget.exercise.demoUrl,
      ...widget.exercise.links.map((l) => l.url),
    ];
    for (final c in candidates) {
      if (c == null || c.trim().isEmpty) continue;
      final id = YoutubePlayerController.convertUrlToId(c.trim());
      if (id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return id;
    }
    final name = widget.exercise.name.toLowerCase();
    for (final e in kFallbackYoutubeIds.entries) {
      if (name.contains(e.key)) return e.value;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _ytId = _youtubeId();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  /// The WebView player is created only on tap, so the sheet opens instantly
  /// with a thumbnail instead of waiting for the iframe to boot.
  void _startVideo() {
    final id = _ytId;
    if (id == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _ytCtrl = YoutubePlayerController.fromVideoId(
        videoId: id,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showFullscreenButton: true,
          strictRelatedVideos: true,
        ),
      );
    });
  }

  Widget _buildYoutubeThumb(String id) {
    return GestureDetector(
      onTap: _startVideo,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: 'https://img.youtube.com/vi/$id/hqdefault.jpg',
              fit: BoxFit.cover,
              placeholder: (_, _) => Container(color: Colors.black),
              errorWidget: (_, _, _) => Container(color: Colors.black),
            ),
            Center(
              child: Container(
                width: 64,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF0000),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _ytCtrl?.close();
    super.dispose();
  }

  String? _visualMediaUrl() {
    final direct = widget.exercise.demoUrl?.trim();
    if (direct != null && direct.isNotEmpty) {
      final lower = direct.toLowerCase();
      if (lower.endsWith('.gif') || lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.webp')) {
        return AppConfig.apiMediaUrl(direct) ?? direct;
      }
    }
    for (final img in widget.exercise.images) {
      final resolved = AppConfig.apiMediaUrl(img.url);
      if (resolved != null && resolved.isNotEmpty) return resolved;
    }
    return null;
  }

  String? _videoWatchUrl() {
    final direct = widget.exercise.demoUrl?.trim();
    if (direct != null && direct.startsWith('http')) return direct;
    if (widget.exercise.links.isNotEmpty) {
      return widget.exercise.links.first.url;
    }
    return null;
  }

  Future<void> _openVideo() async {
    final url = _videoWatchUrl();
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    final g = widget.guide;
    final mediaUrl = _visualMediaUrl();
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomSafe + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header + Muscle Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: g.softBg,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'Target · ${g.muscleGroup}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: g.color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ex.name,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Looping GIF / Image or Animated Tempo Motion Preview
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: _ytCtrl != null
                ? YoutubePlayer(controller: _ytCtrl!, aspectRatio: 16 / 9)
                : _ytId != null
                ? _buildYoutubeThumb(_ytId!)
                : mediaUrl != null
                ? Container(
                    height: 210,
                    color: AppColors.surfaceAlt,
                    child: CachedNetworkImage(
                      imageUrl: mediaUrl,
                      fit: BoxFit.contain,
                      placeholder: (_, _) => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      errorWidget: (_, _, _) => _buildAnimatedMotionCard(g),
                    ),
                  )
                : _buildAnimatedMotionCard(g),
          ),
          const SizedBox(height: 14),

          // Sets / Reps / Tempo strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Icon(Icons.speed_rounded, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${ex.sets} × ${ex.reps}  ·  Tempo: ${g.tempoHint}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Form Cues
          Text(
            'Form checklist',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 10),
          for (final cue in g.formCues)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_rounded, size: 17, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cue,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (ex.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'Trainer note: ${ex.notes}',
                style: TextStyle(fontSize: 12.5, color: AppColors.text),
              ),
            ),
          ],
          if (_ytId == null && _videoWatchUrl() != null) ...[
            const SizedBox(height: 16),
            AppButton(
              title: 'Watch Video Demo',
              icon: Icons.play_circle_outline_rounded,
              onPress: _openVideo,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAnimatedMotionCard(ExerciseGuideInfo g) {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (_, _) {
        final t = Curves.easeInOutSine.transform(_pulseCtrl.value);
        return Container(
          height: 156,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                g.color.withValues(alpha: 0.14),
                g.color.withValues(alpha: 0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: g.color.withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.translate(
                offset: Offset(0, -6 * t + 3),
                child: Transform.scale(
                  scale: 0.94 + 0.12 * t,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: g.softBg,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: g.color.withValues(alpha: 0.22 * t),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Icon(Icons.fitness_center_rounded, size: 28, color: g.color),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t > 0.5 ? 'Concentric · Drive & Breathe Out' : 'Eccentric · Control & Breathe In',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: g.color,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: t,
                    minHeight: 5,
                    backgroundColor: Colors.white.withValues(alpha: 0.6),
                    valueColor: AlwaysStoppedAnimation<Color>(g.color),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
