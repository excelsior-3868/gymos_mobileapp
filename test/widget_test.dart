import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gymos_mobile/main.dart';
import 'package:gymos_mobile/providers/auth_provider.dart';
import 'package:gymos_mobile/providers/branding_provider.dart';
import 'package:gymos_mobile/providers/gym_provider.dart';
import 'package:gymos_mobile/screens/login_screen.dart';
import 'package:gymos_mobile/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestBrandingProvider extends BrandingProvider {
  @override
  Future<void> fetchBranding() async {
    // Avoid spawning real HTTP retry timers in widget tests.
  }
}

void main() {
  testWidgets('Splash transitions smoothly to LoginScreen without errors', (WidgetTester tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});

    final authProvider = (await tester.runAsync(() async {
      final auth = AuthProvider();
      for (int i = 0; i < 40 && !auth.isReady; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return auth;
    }))!;
    expect(authProvider.isReady, isTrue);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider<BrandingProvider>(create: (_) => _TestBrandingProvider()),
          ChangeNotifierProvider(create: (_) => GymProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AuthGate(),
        ),
      ),
    );
    await tester.pump();

    // Splash is visible on top while LoginScreen is pre-mounted and warmed underneath.
    expect(find.text('More Than Fitness. A Way of Healthy Life'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);

    // Advance past the 1850ms minimum splash hold so the 1150ms morph transition starts.
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));

    // Mid-transition (~500ms into 1150ms): both Splash overlay and LoginScreen exist.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('More Than Fitness. A Way of Healthy Life'), findsOneWidget);

    // Complete the remaining transition and confirm Splash overlay is removed cleanly.
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('More Than Fitness. A Way of Healthy Life'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
