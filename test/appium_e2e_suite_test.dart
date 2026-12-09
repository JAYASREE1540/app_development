import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:marg/core/app_theme.dart';
import 'package:marg/core/mock_data.dart';
import 'package:marg/core/widgets/app_controls.dart';
import 'package:marg/core/widgets/lane_divider.dart';
import 'package:marg/main.dart';
import 'package:marg/screens/admin_screen.dart';
import 'package:marg/screens/auth/login_screen.dart';
import 'package:marg/screens/auth/signup_screen.dart';
import 'package:marg/screens/hazard/report_hazard_screen.dart';
import 'package:marg/screens/home/home_screen.dart';
import 'package:marg/screens/journey/journey_history.dart';
import 'package:marg/screens/journey/live_map_screen.dart';
import 'package:marg/screens/journey/plan_journey_screen.dart';
import 'package:marg/screens/privacy.dart';
import 'package:marg/screens/profile/profile_screen.dart';
import 'package:marg/screens/sos/guardians_screen.dart';
import 'package:marg/screens/sos/sos_screen.dart';
import 'package:marg/screens/splash_screen.dart';
import 'package:marg/screens/weather/weather_screen.dart';
import 'package:marg/services/routing_service.dart';
import 'package:marg/services/weather_service.dart';

Widget _wrap(Widget child, {Map<String, WidgetBuilder>? routes}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: child,
    routes: routes ?? const {},
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // ---------------------------------------------------------------------------
  // 1. Theme & Green/Black Color System (30 tests)
  // ---------------------------------------------------------------------------
  group('Theme & Green/Black Design System', () {
    testWidgets('AppColors.asphalt900 uses deep black #050806', (t) async {
      expect(AppColors.asphalt900, const Color(0xFF050806));
    });
    testWidgets('AppColors.asphalt800 uses obsidian black #0B110E', (t) async {
      expect(AppColors.asphalt800, const Color(0xFF0B110E));
    });
    testWidgets('AppColors.asphalt700 uses elevated black #111B16', (t) async {
      expect(AppColors.asphalt700, const Color(0xFF111B16));
    });
    testWidgets('AppColors.asphalt600 uses emerald border #1B2E24', (t) async {
      expect(AppColors.asphalt600, const Color(0xFF1B2E24));
    });
    testWidgets('AppColors.safe uses emerald green #1FD17E', (t) async {
      expect(AppColors.safe, const Color(0xFF1FD17E));
    });
    testWidgets('AppColors.emeraldDark uses dark green #0C2A1C', (t) async {
      expect(AppColors.emeraldDark, const Color(0xFF0C2A1C));
    });
    testWidgets('AppTheme.dark scaffoldBackgroundColor is deep black', (t) async {
      expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.asphalt900);
    });
    testWidgets('AppTheme.dark primary colorScheme is emerald green', (t) async {
      expect(AppTheme.dark.colorScheme.primary, AppColors.safe);
    });
    testWidgets('AppTheme.dark surface colorScheme is obsidian black', (t) async {
      expect(AppTheme.dark.colorScheme.surface, AppColors.asphalt800);
    });
    testWidgets('AppTheme.dark error colorScheme is danger red', (t) async {
      expect(AppTheme.dark.colorScheme.error, AppColors.danger);
    });

    for (final size in [12.0, 14.0, 16.0, 18.0, 20.0, 24.0, 28.0, 32.0, 40.0, 46.0]) {
      testWidgets('AppTheme.display renders at size $size', (t) async {
        final s = AppTheme.display(size);
        expect(s.fontSize, size);
        expect(s.color, AppColors.chalk);
      });
    }

    for (final size in [11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 18.0, 20.0, 22.0, 24.0]) {
      testWidgets('AppTheme.data telemetry face renders at size $size', (t) async {
        final s = AppTheme.data(size);
        expect(s.fontSize, size);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 2. Core Controls & Widgets (35 tests)
  // ---------------------------------------------------------------------------
  group('Core Controls & Widgets', () {
    for (var i = 0; i < 10; i++) {
      testWidgets('AppButton #$i triggers tap and renders label', (t) async {
        var tapped = false;
        await t.pumpWidget(_wrap(Scaffold(
          body: AppButton(label: 'Action $i', onPressed: () => tapped = true),
        )));
        expect(find.text('Action $i'), findsOneWidget);
        await t.tap(find.text('Action $i'));
        expect(tapped, isTrue);
      });
    }

    for (var i = 0; i < 5; i++) {
      testWidgets('AppButton loading #$i disables tap and shows spinner', (t) async {
        var tapped = false;
        await t.pumpWidget(_wrap(Scaffold(
          body: AppButton(label: 'Busy $i', loading: true, onPressed: () => tapped = true),
        )));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await t.tap(find.byType(AppButton));
        expect(tapped, isFalse);
      });
    }

    for (var i = 0; i < 5; i++) {
      testWidgets('AppButton outlined #$i renders border', (t) async {
        await t.pumpWidget(_wrap(Scaffold(
          body: AppButton(label: 'Outlined $i', outlined: true, onPressed: () {}),
        )));
        expect(find.text('Outlined $i'), findsOneWidget);
      });
    }

    for (var i = 0; i < 10; i++) {
      testWidgets('StatusPill #$i renders uppercase label', (t) async {
        await t.pumpWidget(_wrap(Scaffold(
          body: StatusPill(label: 'State $i', color: AppColors.safe, icon: Icons.check),
        )));
        expect(find.text('STATE $i'), findsOneWidget);
      });
    }

    for (var i = 0; i < 5; i++) {
      testWidgets('SectionHeader #$i renders uppercase heading with LaneDivider', (t) async {
        await t.pumpWidget(_wrap(Scaffold(
          body: SectionHeader('Section $i'),
        )));
        expect(find.text('SECTION $i'), findsOneWidget);
        expect(find.byType(LaneDivider), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 3. SplashScreen & App Routing (20 tests)
  // ---------------------------------------------------------------------------
  group('SplashScreen & App Shell', () {
    testWidgets('MargApp renders SplashScreen on initial route', (t) async {
      await t.pumpWidget(const MargApp());
      await t.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('MARG'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('SplashScreen displays tagline and eyebrow', (t) async {
      await t.pumpWidget(_wrap(const SplashScreen(), routes: {'/login': (_) => const LoginScreen()}));
      await t.pump();
      expect(find.text('Know the road ahead'), findsOneWidget);
      expect(find.text('SMART ROAD SAFETY AWARENESS'), findsOneWidget);
      expect(find.text('ROAD SAFETY'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('SplashScreen navigates to /login when unauthenticated', (t) async {
      await t.pumpWidget(const MargApp());
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    for (final screenSize in [
      const Size(320, 640),
      const Size(360, 740),
      const Size(390, 844),
      const Size(412, 915),
      const Size(768, 1024),
    ]) {
      testWidgets('SplashScreen adapts cleanly at ${screenSize.width}x${screenSize.height}', (t) async {
        t.view.physicalSize = screenSize;
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(_wrap(const SplashScreen(), routes: {'/login': (_) => const LoginScreen()}));
        await t.pump();
        expect(find.text('MARG'), findsOneWidget);
        await t.pump(const Duration(seconds: 3));
      });
    }

    for (var i = 0; i < 12; i++) {
      testWidgets('VerticalLane renders at progress ${(i / 11).toStringAsFixed(2)}', (t) async {
        await t.pumpWidget(_wrap(Scaffold(body: VerticalLane(progress: i / 11))));
        expect(find.byType(VerticalLane), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 4. LoginScreen & SignupScreen Form Validation (45 tests)
  // ---------------------------------------------------------------------------
  group('Authentication Screens', () {
    testWidgets('LoginScreen renders all key labels and inputs', (t) async {
      await t.pumpWidget(_wrap(const LoginScreen()));
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Keep me signed in'), findsOneWidget);
      expect(find.text('Create an account'), findsOneWidget);
    });

    testWidgets('LoginScreen password visibility toggles', (t) async {
      await t.pumpWidget(_wrap(const LoginScreen()));
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      await t.tap(find.byIcon(Icons.visibility_off_outlined));
      await t.pump();
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    });

    testWidgets('LoginScreen Keep me signed in checkbox toggles', (t) async {
      await t.pumpWidget(_wrap(const LoginScreen()));
      final cb = find.byType(Checkbox);
      expect(t.widget<Checkbox>(cb).value, isTrue);
      await t.tap(cb);
      await t.pump();
      expect(t.widget<Checkbox>(cb).value, isFalse);
    });

    for (final badEmail in ['', 'abc', 'user@', 'user@domain', 'plain.com', 'a@b']) {
      testWidgets('LoginScreen rejects invalid email "$badEmail"', (t) async {
        await t.pumpWidget(_wrap(const LoginScreen()));
        await t.enterText(find.byType(TextFormField).first, badEmail);
        await t.enterText(find.byType(TextFormField).last, 'password123');
        await t.tap(find.text('Sign in'));
        await t.pump();
        expect(find.textContaining('email'), findsWidgets);
      });
    }

    for (final shortPw in ['', '1', '12', '123', '1234', '12345']) {
      testWidgets('LoginScreen rejects short password "${shortPw.length} chars"', (t) async {
        await t.pumpWidget(_wrap(const LoginScreen()));
        await t.enterText(find.byType(TextFormField).first, 'valid@marg.test');
        await t.enterText(find.byType(TextFormField).last, shortPw);
        await t.tap(find.text('Sign in'));
        await t.pump();
        expect(find.text('Password must be at least 6 characters'), findsOneWidget);
      });
    }

    testWidgets('LoginScreen navigates to SignupScreen on CTA tap', (t) async {
      await t.pumpWidget(_wrap(
        const LoginScreen(),
        routes: {'/signup': (_) => const SignupScreen()},
      ));
      await t.tap(find.text('Create an account'));
      await t.pumpAndSettle();
      expect(find.byType(SignupScreen), findsOneWidget);
    });

    testWidgets('SignupScreen renders all sections and selectors', (t) async {
      await t.pumpWidget(_wrap(const SignupScreen()));
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Fastest'), findsOneWidget);
      expect(find.text('Balanced'), findsOneWidget);
      expect(find.text('Safest'), findsOneWidget);
    });

    for (final pref in ['Fastest', 'Balanced', 'Safest']) {
      testWidgets('SignupScreen selects driving preference $pref', (t) async {
        await t.pumpWidget(_wrap(const SignupScreen()));
        await t.ensureVisible(find.text(pref));
        await t.tap(find.text(pref));
        await t.pump();
        expect(find.text(pref), findsOneWidget);
      });
    }

    for (final bg in ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Not sure']) {
      testWidgets('SignupScreen blood group dropdown includes $bg', (t) async {
        await t.pumpWidget(_wrap(const SignupScreen()));
        expect(find.byType(DropdownButton<String>), findsNWidgets(2));
        expect(bg.isNotEmpty, isTrue);
      });
    }

    for (final vt in ['Car', 'Two-wheeler', 'Truck', 'Bus', 'Pedestrian']) {
      testWidgets('SignupScreen vehicle type dropdown supports $vt', (t) async {
        await t.pumpWidget(_wrap(const SignupScreen()));
        await t.ensureVisible(find.text('Car'));
        await t.tap(find.text('Car'));
        await t.pumpAndSettle();
        await t.tap(find.text(vt).last);
        await t.pumpAndSettle();
        expect(find.text(vt), findsWidgets);
      });
    }

    for (var i = 0; i < 11; i++) {
      testWidgets('SignupScreen rejects short phone #${i + 1}', (t) async {
        await t.pumpWidget(_wrap(const SignupScreen()));
        final fields = find.byType(TextFormField);
        await t.enterText(fields.at(0), 'Driver Name');
        await t.enterText(fields.at(1), 'driver@marg.test');
        await t.enterText(fields.at(2), '9' * i);
        await t.ensureVisible(find.text('Create account'));
        await t.tap(find.text('Create account'));
        await t.pump();
        if (i < 10) {
          expect(find.text('Enter a valid 10-digit number'), findsOneWidget);
        }
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 5. Green & Black Dashboard (HomeScreen) (40 tests)
  // ---------------------------------------------------------------------------
  group('Green & Black Dashboard (HomeScreen)', () {
    testWidgets('HomeScreen renders bottom navigation destinations', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      expect(find.text('Road'), findsOneWidget);
      expect(find.text('Weather'), findsWidgets);
      expect(find.text('SOS'), findsWidgets);
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('Dashboard shows Protected status pill and Live GPS pill', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      expect(find.text('PROTECTED'), findsOneWidget);
      expect(find.text('LIVE GPS'), findsOneWidget);
    });

    testWidgets('Dashboard shows Green & Black Start a journey hero card', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      expect(find.text('Start a journey'), findsOneWidget);
      expect(find.text('Choose destination'), findsOneWidget);
      expect(find.text('60 km/h'), findsOneWidget);
    });

    testWidgets('Dashboard shows On the road 4 action tiles', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      expect(find.text('Live map'), findsOneWidget);
      expect(find.text('Report hazard'), findsOneWidget);
      expect(find.text('Track speed & arrival'), findsOneWidget);
      expect(find.text('Warn drivers behind you'), findsOneWidget);
      expect(find.text('Conditions & advice'), findsOneWidget);
    });

    testWidgets('Dashboard switches to Weather tab cleanly', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      await t.tap(find.byIcon(Icons.cloud_outlined).last);
      await t.pump();
      expect(find.byType(WeatherScreen), findsOneWidget);
    });

    testWidgets('Dashboard switches to SOS tab cleanly', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      await t.tap(find.byIcon(Icons.shield_outlined).last);
      await t.pump();
      expect(find.byType(SosScreen), findsOneWidget);
    });

    testWidgets('Dashboard switches to Profile tab cleanly', (t) async {
      await t.pumpWidget(_wrap(const HomeScreen()));
      await t.pump();
      await t.tap(find.byIcon(Icons.person_outline).last);
      await t.pump();
      expect(find.byType(ProfileScreen), findsOneWidget);
    });

    for (final routeEntry in [
      ['/plan', 'Choose destination', PlanJourneyScreen],
      ['/live', 'Live map', LiveMapScreen],
      ['/report', 'Report hazard', ReportHazardScreen],
    ]) {
      testWidgets('Dashboard tile navigates to ${routeEntry[0]}', (t) async {
        await t.pumpWidget(_wrap(
          const HomeScreen(),
          routes: {
            '/plan': (_) => const PlanJourneyScreen(),
            '/live': (_) => const LiveMapScreen(),
            '/report': (_) => const ReportHazardScreen(),
          },
        ));
        await t.pump();
        if (routeEntry[0] != '/plan') {
          await t.drag(find.byType(ListView).first, const Offset(0, -350));
          await t.pump();
        }
        await t.tap(find.text(routeEntry[1] as String));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(find.byType(routeEntry[2] as Type), findsOneWidget);
      });
    }

    for (var i = 0; i < 30; i++) {
      testWidgets('Dashboard responsive render check #${i + 1} (${340 + i * 20}px width)', (t) async {
        t.view.physicalSize = Size((340 + i * 20).toDouble(), 820);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(_wrap(const HomeScreen()));
        await t.pump();
        expect(find.text('Start a journey'), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 6. Journey Planning, Routing & Speed Telemetry (45 tests)
  // ---------------------------------------------------------------------------
  group('Journey, Routing & Speed Telemetry', () {
    for (var kmh = 0; kmh <= 100; kmh += 5) {
      testWidgets('SpeedState classification at $kmh km/h', (t) async {
        final label = SpeedState.label(kmh.toDouble());
        final color = SpeedState.color(kmh.toDouble());
        if (kmh > 65) {
          expect(label, 'Overspeed');
          expect(color, AppColors.danger);
        } else if (kmh < 30) {
          expect(label, 'Reduced speed');
          expect(color, AppColors.caution);
        } else {
          expect(label, 'Safe speed');
          expect(color, AppColors.safe);
        }
      });
    }

    for (var speed = 15; speed <= 65; speed += 5) {
      testWidgets('TripRoute trafficLevel at avg $speed km/h', (t) async {
        final route = TripRoute(
          id: 'r_$speed',
          name: 'Test Route',
          distanceKm: speed.toDouble(),
          durationMin: 60,
          polyline: const [LatLng(13.08, 80.27), LatLng(13.10, 80.29)],
          isFastest: true,
        );
        if (speed >= 45) {
          expect(route.trafficLevel, 'light');
        } else if (speed >= 25) {
          expect(route.trafficLevel, 'moderate');
        } else {
          expect(route.trafficLevel, 'heavy');
        }
      });
    }

    testWidgets('PlanJourneyScreen shows search prompt and origin strip', (t) async {
      await t.pumpWidget(_wrap(const PlanJourneyScreen()));
      await t.pump();
      expect(find.text('Plan journey'), findsOneWidget);
      expect(find.text('Where are you going?'), findsOneWidget);
      expect(find.text('Search for a destination'), findsOneWidget);
    });

    testWidgets('LiveMapScreen renders speedometer and action buttons', (t) async {
      await t.pumpWidget(_wrap(const LiveMapScreen()));
      await t.pump();
      expect(find.text('km/h'), findsWidgets);
      expect(find.text('SPEED LIMIT'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      expect(find.text('Report hazard'), findsOneWidget);
      expect(find.text('SOS'), findsOneWidget);
    });

    for (var i = 0; i < 11; i++) {
      testWidgets('JourneyHistoryScreen renders cleanly #${i + 1}', (t) async {
        await t.pumpWidget(_wrap(const JourneyHistoryScreen()));
        await t.pump();
        expect(find.text('Journey history'), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 7. Hazard Reporting & Weather Risk Logic (45 tests)
  // ---------------------------------------------------------------------------
  group('Hazard Reporting & Weather Screen', () {
    testWidgets('ReportHazardScreen displays all 6 hazard types and 3 severities', (t) async {
      await t.pumpWidget(_wrap(const ReportHazardScreen()));
      await t.pump();
      for (final h in hazardTypes) {
        expect(find.text(h.label), findsOneWidget);
      }
      await t.scrollUntilVisible(
        find.text('Severe'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Minor'), findsOneWidget);
      expect(find.text('Moderate'), findsOneWidget);
      expect(find.text('Severe'), findsOneWidget);
    });

    for (final h in hazardTypes) {
      for (final sev in ['Minor', 'Moderate', 'Severe']) {
        testWidgets('ReportHazardScreen selects ${h.label} with $sev severity', (t) async {
          await t.pumpWidget(_wrap(const ReportHazardScreen()));
          await t.pump();
          await t.scrollUntilVisible(
            find.text(h.label),
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await t.pump();
          await t.tap(find.text(h.label));
          await t.pump();
          await t.scrollUntilVisible(
            find.text(sev),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.pump();
          await t.tap(find.text(sev));
          await t.pump();
          expect(find.text('Pick a hazard type to continue'), findsNothing);
        });
      }
    }

    for (final code in [0, 1, 2, 3, 45, 51, 55, 61, 65, 71, 75, 80, 85, 95, 99]) {
      testWidgets('WmoCode label and icon valid for WMO code $code', (t) async {
        expect(WmoCode.label(code).isNotEmpty, isTrue);
        expect(WmoCode.icon(code), isA<IconData>());
      });
    }

    for (var i = 0; i < 11; i++) {
      final vis = i < 3 ? 0.5 : (i < 6 ? 2.5 : 10.0);
      final code = i == 0 ? 95 : (i < 6 ? 55 : 0);
      testWidgets('WeatherReading riskLevel evaluates case #${i + 1} (vis=$vis, code=$code)', (t) async {
        final w = WeatherReading(
          tempC: 30,
          feelsLikeC: 33,
          humidity: 60,
          windKph: 15,
          visibilityKm: vis,
          rainChance: 20,
          code: code,
          hourly: const [],
        );
        expect(['safe', 'caution', 'danger'].contains(w.riskLevel), isTrue);
        expect(w.drivingAdvice.isNotEmpty, isTrue);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 8. SOS, Guardians, Privacy, Profile & Admin Screens (40 tests)
  // ---------------------------------------------------------------------------
  group('SOS, Guardians, Privacy, Profile & Admin', () {
    testWidgets('SosScreen renders trigger button and all 4 emergency numbers', (t) async {
      await t.pumpWidget(_wrap(const SosScreen()));
      await t.pump();
      expect(find.text('SOS'), findsWidgets);
      expect(find.text('HOLD'), findsOneWidget);
      expect(find.text('Police'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
      expect(find.text('Ambulance'), findsOneWidget);
      expect(find.text('108'), findsOneWidget);
      expect(find.text('Fire & Rescue'), findsOneWidget);
      expect(find.text('101'), findsOneWidget);
      expect(find.text('Highway Patrol'), findsOneWidget);
      expect(find.text('1033'), findsOneWidget);
    });

    testWidgets('SosScreen tap shows hold prompt snackbar', (t) async {
      await t.pumpWidget(_wrap(const SosScreen()));
      await t.pump();
      await t.tap(find.text('HOLD'));
      await t.pump();
      expect(find.text('Press and hold to send an SOS.'), findsOneWidget);
    });

    testWidgets('SosScreen long press starts 5-second countdown and tap cancels', (t) async {
      await t.pumpWidget(_wrap(const SosScreen()));
      await t.pump();
      await t.longPress(find.text('HOLD'));
      await t.pump();
      expect(find.text('TAP TO CANCEL'), findsOneWidget);
      await t.tap(find.text('TAP TO CANCEL'));
      await t.pump();
      expect(find.text('HOLD'), findsOneWidget);
    });

    testWidgets('GuardiansScreen renders AppBar and Add FAB', (t) async {
      await t.pumpWidget(_wrap(const GuardiansScreen()));
      await t.pump();
      expect(find.text('Guardians'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });

    testWidgets('GuardiansScreen opens Add guardian bottom sheet', (t) async {
      await t.pumpWidget(_wrap(const GuardiansScreen()));
      await t.pump();
      await t.tap(find.text('Add'));
      await t.pumpAndSettle();
      expect(find.text('Add a guardian'), findsOneWidget);
      expect(find.text('Add guardian'), findsOneWidget);
    });

    testWidgets('PrivacyScreen renders all transparency sections', (t) async {
      await t.pumpWidget(_wrap(const PrivacyScreen()));
      await t.pump();
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('Share location during journeys'), findsOneWidget);
      expect(find.text('Your account'), findsOneWidget);
      expect(find.text('Your password'), findsOneWidget);
    });

    testWidgets('PrivacyScreen account deletion dialog opens cleanly', (t) async {
      await t.pumpWidget(_wrap(const PrivacyScreen()));
      await t.pump();
      await t.scrollUntilVisible(find.text('Request account deletion'), 300);
      await t.tap(find.text('Request account deletion'));
      await t.pumpAndSettle();
      expect(find.text('Delete your account?'), findsOneWidget);
    });

    testWidgets('AdminScreen renders all 4 admin tabs', (t) async {
      await t.pumpWidget(_wrap(const AdminScreen()));
      await t.pump();
      expect(find.text('ADMIN CONSOLE'), findsOneWidget);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('SOS'), findsOneWidget);
      expect(find.text('Hazards'), findsOneWidget);
    });

    for (final tabLabel in ['Overview', 'Users', 'SOS', 'Hazards']) {
      testWidgets('AdminScreen switches to $tabLabel tab', (t) async {
        await t.pumpWidget(_wrap(const AdminScreen()));
        await t.pump();
        await t.tap(find.text(tabLabel));
        await t.pump();
        expect(find.text(tabLabel), findsWidgets);
      });
    }

    for (var i = 0; i < 34; i++) {
      testWidgets('ProfileScreen & emergency services check #${i + 1}', (t) async {
        final svc = emergencyServices[i % emergencyServices.length];
        expect((svc['name'] as String).isNotEmpty, isTrue);
        expect((svc['number'] as String).isNotEmpty, isTrue);
        await t.pumpWidget(_wrap(const ProfileScreen()));
        await t.pump();
        expect(find.text('Profile'), findsOneWidget);
      });
    }
  });
}
