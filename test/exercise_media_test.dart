import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymos_mobile/models/models.dart';
import 'package:gymos_mobile/services/config.dart';
import 'package:gymos_mobile/widgets/exercise_media_widgets.dart';

void main() {
  group('AppConfig.apiMediaUrl', () {
    setUp(() {
      AppConfig.customOrigin = 'https://fitmaxim.netcarenepal.com';
    });

    tearDown(() {
      AppConfig.customOrigin = null;
    });

    test('resolves server-relative /media paths under /api', () {
      expect(
        AppConfig.apiMediaUrl('/media/exercises/fedb-3_4_Sit-Up-0.jpg'),
        'https://fitmaxim.netcarenepal.com/api/media/exercises/fedb-3_4_Sit-Up-0.jpg',
      );
    });

    test('does not duplicate /api prefix when already present', () {
      expect(
        AppConfig.apiMediaUrl('/api/media/exercises/sample.jpg'),
        'https://fitmaxim.netcarenepal.com/api/media/exercises/sample.jpg',
      );
    });

    test('passes through absolute https URLs and returns null for empty input', () {
      expect(
        AppConfig.apiMediaUrl('https://cdn.example.com/photo.jpg'),
        'https://cdn.example.com/photo.jpg',
      );
      expect(AppConfig.apiMediaUrl(null), isNull);
      expect(AppConfig.apiMediaUrl('   '), isNull);
    });
  });

  group('RoutineExercise media defensive parsing', () {
    test('parses valid images and links in order and skips invalid entries', () {
      final ex = RoutineExercise.fromJson({
        'exerciseId': 'ex-1',
        'name': 'Barbell Bench Press - Medium Grip',
        'sets': 4,
        'reps': '8-10',
        'restSeconds': 90,
        'notes': 'Keep elbows at 45°',
        'media': [
          {'id': 'm1', 'type': 'image', 'url': '/media/exercises/bench-0.jpg'},
          {'id': 'm2', 'type': 'unknown', 'url': '/media/exercises/skip.jpg'},
          {'id': 'm3', 'type': 'image', 'url': ''},
          {'id': 'm4', 'type': 'image'},
          {'id': 'm5', 'type': 'image', 'url': '/media/exercises/bench-1.jpg'},
          {
            'id': 'm6',
            'type': 'link',
            'url': 'https://youtu.be/abc',
            'label': 'Form video',
          },
          {
            'id': 'm7',
            'type': 'link',
            'url': 'https://www.youtube.com/watch?v=xyz',
            'label': null,
          },
          {
            'id': 'm8',
            'type': 'link',
            'url': 'javascript:alert(1)',
            'label': 'Bad scheme',
          },
          'not-a-map',
        ],
      });

      expect(ex.images.length, 2);
      expect(ex.images[0].url, '/media/exercises/bench-0.jpg');
      expect(ex.images[1].url, '/media/exercises/bench-1.jpg');

      expect(ex.links.length, 2);
      expect(ex.links[0].displayLabel, 'Form video');
      expect(ex.links[1].displayLabel, 'youtube.com');
    });

    test('treats missing or empty media as empty list', () {
      final legacy = RoutineExercise.fromJson({
        'name': 'Push Ups',
        'sets': 3,
        'reps': '15',
        'restSeconds': 60,
        'notes': '',
      });
      expect(legacy.media, isEmpty);
      expect(legacy.images, isEmpty);
      expect(legacy.links, isEmpty);

      final emptyMedia = RoutineExercise.fromJson({
        'name': 'Plank',
        'sets': 3,
        'reps': '60s',
        'restSeconds': 45,
        'notes': '',
        'media': [],
      });
      expect(emptyMedia.media, isEmpty);
    });
  });

  group('ExerciseViewButton & Popup/Maximize Gallery', () {
    setUp(() {
      AppConfig.customOrigin = 'https://fitmaxim.netcarenepal.com';
    });

    tearDown(() {
      AppConfig.customOrigin = null;
    });

    Widget fakeImage(BuildContext context, String url, BoxFit fit) {
      return Container(
        key: ValueKey('img:$url'),
        color: Colors.blueGrey.shade100,
        alignment: Alignment.center,
        child: Text(url.split('/').last, overflow: TextOverflow.ellipsis),
      );
    }

    testWidgets(
      'View exercise icon opens popup, supports swipe, maximizes to full screen, pinch-zooms, and closes',
      (tester) async {
        final images = List.generate(
          5,
          (i) => ExerciseMedia(
            id: 'img-$i',
            type: ExerciseMediaType.image,
            url: '/media/exercises/photo-$i.jpg',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ExerciseViewButton(
                exerciseName: 'Goblet Squat',
                images: images,
                imageBuilder: fakeImage,
              ),
            ),
          ),
        );

        // Tap the View exercise icon -> opens popup (not full-screen yet).
        expect(find.byTooltip('View exercise'), findsOneWidget);
        await tester.tap(find.byTooltip('View exercise'));
        await tester.pumpAndSettle();

        expect(find.byType(ExerciseImageGallery), findsOneWidget);
        expect(find.text('Goblet Squat'), findsOneWidget);
        expect(find.text('1 / 5'), findsOneWidget);
        expect(find.byTooltip('Maximize'), findsOneWidget);
        expect(find.text('Full screen'), findsOneWidget);
        expect(find.byTooltip('Minimize'), findsNothing);

        // Swipe left inside popup -> advances to 2 / 5.
        await tester.drag(find.byType(PageView), const Offset(-320, 0));
        await tester.pumpAndSettle();
        expect(find.text('2 / 5'), findsOneWidget);

        // Tap Maximize -> enters full screen preserving page 2 / 5.
        await tester.tap(find.byTooltip('Maximize'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Minimize'), findsOneWidget);
        expect(find.byTooltip('Maximize'), findsNothing);
        expect(find.text('2 / 5'), findsOneWidget);

        // Swipe left in full screen -> advances to 3 / 5.
        await tester.drag(find.byType(PageView), const Offset(-500, 0));
        await tester.pumpAndSettle();
        expect(find.text('3 / 5'), findsOneWidget);

        // Pinch-to-zoom locks PageView swiping; double-tap resets zoom.
        final center = tester.getCenter(find.byType(PageView));
        final g1 = await tester.startGesture(center - const Offset(30, 0));
        final g2 = await tester.startGesture(center + const Offset(30, 0));
        await tester.pump();
        await g1.moveBy(const Offset(-60, 0));
        await g2.moveBy(const Offset(60, 0));
        await tester.pump();
        await g1.up();
        await g2.up();
        await tester.pumpAndSettle();

        expect(
          tester.widget<PageView>(find.byType(PageView)).physics,
          isA<NeverScrollableScrollPhysics>(),
        );

        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(center);
        await tester.pumpAndSettle();

        expect(
          tester.widget<PageView>(find.byType(PageView)).physics,
          isA<PageScrollPhysics>(),
        );

        // Tap Minimize -> returns to popup preserving page 3 / 5.
        await tester.tap(find.byTooltip('Minimize'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Maximize'), findsOneWidget);
        expect(find.text('3 / 5'), findsOneWidget);

        // Close popup.
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(ExerciseImageGallery), findsNothing);
      },
    );

    testWidgets('hides View exercise icon when images list is empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExerciseViewButton(
              exerciseName: 'Plank',
              images: [],
            ),
          ),
        ),
      );

      expect(find.byTooltip('View exercise'), findsNothing);
    });
  });

  group('ExerciseLinkChips', () {
    testWidgets('renders label or domain, launches external URI, and shows snackbar on failure', (tester) async {
      final launchedUris = <Uri>[];
      var shouldSucceed = true;

      const links = [
        ExerciseMedia(
          id: 'l1',
          type: ExerciseMediaType.link,
          url: 'https://youtu.be/abc',
          label: 'Form video',
        ),
        ExerciseMedia(
          id: 'l2',
          type: ExerciseMediaType.link,
          url: 'https://www.exrx.net/WeightExercises/PectoralSternal/BBBenchPress',
          label: null,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExerciseLinkChips(
              links: links,
              urlLauncher: (uri) async {
                launchedUris.add(uri);
                return shouldSucceed;
              },
            ),
          ),
        ),
      );

      expect(find.text('Form video'), findsOneWidget);
      expect(find.text('exrx.net'), findsOneWidget);

      await tester.tap(find.text('Form video'));
      await tester.pump();
      expect(launchedUris.last.toString(), 'https://youtu.be/abc');
      expect(find.byType(SnackBar), findsNothing);

      shouldSucceed = false;
      await tester.tap(find.text('exrx.net'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text("Couldn't open exrx.net."), findsOneWidget);
    });
  });
}
