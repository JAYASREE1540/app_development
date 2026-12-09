import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:marg/core/app_theme.dart';
import 'package:marg/main.dart';
import 'package:marg/screens/home/home_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('MargApp renders SplashScreen and dark Green & Black theme',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MargApp());
    await tester.pump();

    expect(find.text('MARG'), findsOneWidget);
    expect(find.text('ROAD SAFETY'), findsOneWidget);

    // Flush the splash navigation timer before test teardown.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('HomeScreen dashboard renders Green & Black actions and nav',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const HomeScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Start a journey'), findsOneWidget);
    expect(find.text('Choose destination'), findsOneWidget);
    expect(find.text('Live map'), findsOneWidget);
    expect(find.text('Report hazard'), findsOneWidget);
    expect(find.text('Road'), findsOneWidget);
    expect(find.text('Weather'), findsWidgets);
    expect(find.text('SOS'), findsWidgets);
    expect(find.text('Profile'), findsOneWidget);
  });
}
