import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/main.dart';
import 'package:tada/services/supabase_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseService.instance.initialize();
    await SupabaseService.instance.signOut();
  });

  testWidgets('TaDa dashboard smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify app brand and header are displayed
    expect(find.text('TaDa'), findsOneWidget);
    expect(find.text('SCRATCHPAD'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('New Project'), findsOneWidget);

    // Verify Profile button is present on the home page
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('Tapping profile opens AuthDialog and allows guest login/logout', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Tap Profile button
    final profileButton = find.text('Profile');
    expect(profileButton, findsOneWidget);
    await tester.tap(profileButton);
    await tester.pumpAndSettle();

    // Verify AuthDialog opened
    expect(find.text('Welcome to TaDa', skipOffstage: false), findsNothing);
    expect(find.text('Sign In', skipOffstage: false), findsWidgets);
    expect(find.text('Create Account', skipOffstage: false), findsWidgets);
    expect(find.text('Continue as Guest', skipOffstage: false), findsOneWidget);

    // Switch to Create Account tab
    await tester.tap(find.text('Create Account').first);
    await tester.pumpAndSettle();

    // Fill in credentials using TextField indices
    final emailField = find.byType(TextField).first;
    expect(emailField, findsOneWidget);
    await tester.enterText(emailField, 'testuser@example.com');

    final passwordField = find.byType(TextField).last;
    expect(passwordField, findsOneWidget);
    await tester.enterText(passwordField, 'secret123');

    // Submit Create Account
    final submitButton = find.byType(ElevatedButton);
    expect(submitButton, findsOneWidget);
    await tester.tap(submitButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Now user should be authenticated and email displayed on home page
    expect(SupabaseService.instance.isAuthenticated, isTrue);
    expect(find.text('testuser@example.com'), findsOneWidget);

    // Tap authenticated profile button
    final profileAccountButton = find.byTooltip('Account (testuser@example.com)');
    expect(profileAccountButton, findsOneWidget);
    await tester.tap(profileAccountButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // UserProfileDialog should appear
    expect(find.text('Account Profile'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);

    // Tap Sign Out
    await tester.tap(find.text('Sign Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Should return to unauthenticated Profile button
    expect(find.text('Profile'), findsOneWidget);
    expect(SupabaseService.instance.isAuthenticated, isFalse);
  });

  testWidgets('Auth dialog intercepts common email typos before sending', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Tap Profile button
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    // Enter a typo email like test@gmial.com
    final emailField = find.byType(TextField).first;
    await tester.enterText(emailField, 'test@gmial.com');

    final passwordField = find.byType(TextField).last;
    await tester.enterText(passwordField, 'secret123');

    // Click Sign In
    final submitButton = find.byType(ElevatedButton);
    await tester.tap(submitButton);
    await tester.pump();

    // Verify warning is displayed
    expect(
      find.text('Did you mean @gmail.com? Please check your email for typos.'),
      findsOneWidget,
    );
  });
}
