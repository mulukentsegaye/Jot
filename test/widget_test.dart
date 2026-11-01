import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/main.dart';
import 'package:tada/models/project.dart';
import 'package:tada/models/task_item.dart';
import 'package:tada/screens/project_workspace_screen.dart';
import 'package:tada/services/supabase_service.dart';
import 'package:tada/widgets/task_tile.dart';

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

  testWidgets('ProjectWorkspaceScreen renders modern segmented mobile tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final testProject = Project(
      id: 'p-test',
      name: 'Mobile Test Project',
      createdAt: DateTime.now(),
      activeTaskCount: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectWorkspaceScreen(project: testProject),
      ),
    );
    await tester.pumpAndSettle();

    // Verify tabs rendered with modern labels and counts
    expect(find.text('Idea'), findsOneWidget);
    expect(find.text('Working'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Tested'), findsOneWidget);

    // Tap on 'Working' tab
    await tester.tap(find.text('Working'));
    await tester.pumpAndSettle();

    // Verify switching tabs functions seamlessly
    expect(find.text('No Working tasks'), findsOneWidget);
  });

  testWidgets('TaskTile for tested status has no arrow or finish buttons, only delete', (WidgetTester tester) async {
    final testedTask = TaskItem(
      id: 't-tested-1',
      projectId: 'p-test',
      content: 'Verified production deployment',
      status: TaskStatus.tested,
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskTile(
            task: testedTask,
            onAdvance: (_) {},
            onFinish: (_) {},
            onDelete: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify task content
    expect(find.text('Verified production deployment'), findsOneWidget);

    // Verify NO advance arrow button or finish button exists
    expect(find.byTooltip('Advance to Tested'), findsNothing);
    expect(find.byTooltip('Mark Done'), findsNothing);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);

    // Verify only manual Delete button is present
    expect(find.byTooltip('Delete'), findsOneWidget);

    // Verify Dismissible only allows endToStart (swipe left to delete)
    final dismissible = tester.widget<Dismissible>(find.byType(Dismissible));
    expect(dismissible.direction, DismissDirection.endToStart);
  });
}
