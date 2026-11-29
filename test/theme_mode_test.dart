import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gymos_mobile/providers/theme_provider.dart';
import 'package:gymos_mobile/theme/app_theme.dart';
import 'package:gymos_mobile/widgets/ui_components.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppColors.syncBrightness(Brightness.light);
  });

  tearDown(() {
    AppColors.syncBrightness(Brightness.light);
  });

  group('ThemeProvider persistence & state', () {
    test('defaults to ThemeMode.system when nothing is stored', () async {
      final provider = ThemeProvider();
      await provider.init();
      expect(provider.themeMode, ThemeMode.system);
      provider.dispose();
    });

    test('persists Light, Dark, and System choices in SharedPreferences', () async {
      final provider = ThemeProvider();
      await provider.init();

      await provider.setThemeMode(ThemeMode.dark);
      expect(provider.themeMode, ThemeMode.dark);
      expect(provider.isDarkActive, isTrue);
      expect(AppColors.isDark, isTrue);
      expect(AppColors.bg, const Color(0xFF0B111E));
      expect(AppColors.surface, const Color(0xFF141D2E));

      // Fresh instance loads persisted dark preference.
      final restoredDark = ThemeProvider();
      await restoredDark.init();
      expect(restoredDark.themeMode, ThemeMode.dark);
      expect(restoredDark.isDarkActive, isTrue);

      await restoredDark.setThemeMode(ThemeMode.light);
      expect(restoredDark.themeMode, ThemeMode.light);
      expect(restoredDark.isDarkActive, isFalse);
      expect(AppColors.isDark, isFalse);
      expect(AppColors.bg, const Color(0xFFF4F7FB));

      final restoredLight = ThemeProvider();
      await restoredLight.init();
      expect(restoredLight.themeMode, ThemeMode.light);

      await restoredLight.setThemeMode(ThemeMode.system);
      final restoredSystem = ThemeProvider();
      await restoredSystem.init();
      expect(restoredSystem.themeMode, ThemeMode.system);

      provider.dispose();
      restoredDark.dispose();
      restoredLight.dispose();
      restoredSystem.dispose();
    });
  });

  group('3-way Light / Dark / System SegmentedPicker integration', () {
    testWidgets('switching Light -> Dark -> System updates Theme brightness and AppCard surface', (tester) async {
      final themeProvider = ThemeProvider();
      await themeProvider.init();

      Brightness? observedBrightness;
      Color? observedBg;

      await tester.pumpWidget(
        ChangeNotifierProvider<ThemeProvider>.value(
          value: themeProvider,
          child: Consumer<ThemeProvider>(
            builder: (context, theme, _) => MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: theme.themeMode,
              builder: (ctx, child) {
                AppColors.syncBrightness(Theme.of(ctx).brightness);
                return child ?? const SizedBox.shrink();
              },
              home: Builder(
                builder: (ctx) {
                  observedBrightness = Theme.of(ctx).brightness;
                  observedBg = AppColors.bg;
                  return Scaffold(
                    backgroundColor: AppColors.bg,
                    body: AppCard(
                      child: SegmentedPicker<ThemeMode>(
                        options: const [
                          (
                            value: ThemeMode.light,
                            label: 'Light',
                            icon: Icons.light_mode_outlined,
                          ),
                          (
                            value: ThemeMode.dark,
                            label: 'Dark',
                            icon: Icons.dark_mode_outlined,
                          ),
                          (
                            value: ThemeMode.system,
                            label: 'System',
                            icon: Icons.brightness_auto_outlined,
                          ),
                        ],
                        selected: theme.themeMode,
                        onSelected: (mode) => theme.setThemeMode(mode),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(observedBrightness, Brightness.light);
      expect(observedBg, const Color(0xFFF4F7FB));

      // Switch to Dark
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(themeProvider.themeMode, ThemeMode.dark);
      expect(observedBrightness, Brightness.dark);
      expect(observedBg, const Color(0xFF0B111E));

      // Switch to Light
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(themeProvider.themeMode, ThemeMode.light);
      expect(observedBrightness, Brightness.light);
      expect(observedBg, const Color(0xFFF4F7FB));

      // Switch to System
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(themeProvider.themeMode, ThemeMode.system);
      expect(observedBrightness, Brightness.light);
    });
  });
}
