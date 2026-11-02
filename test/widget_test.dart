import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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

  testWidgets('Tapping profile opens AuthDialog and allows guest mode', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Tap Profile button
    final profileButton = find.text('Profile');
    expect(profileButton, findsOneWidget);
    await tester.tap(profileButton);
    await tester.pumpAndSettle();

    // Verify AuthDialog opened
    expect(find.text('Sign In', skipOffstage: false), findsWidgets);
    expect(find.text('Create Account', skipOffstage: false), findsWidgets);
    expect(find.text('Continue as Guest', skipOffstage: false), findsOneWidget);

    // Switch to Create Account tab
    await tester.tap(find.text('Create Account').first);
    await tester.pumpAndSettle();

    // Verify Name field is present with placeholder
    final nameField = find.byKey(const ValueKey('auth_name_field'));
    expect(nameField, findsOneWidget);
    final nameWidget = tester.widget<TextField>(nameField);
    expect(nameWidget.decoration?.hintText, 'e.g. Alex Johnson');
    await tester.enterText(nameField, 'Alex Johnson');

    // Fill in email and password
    final emailField = find.byKey(const ValueKey('auth_email_field'));
    expect(emailField, findsOneWidget);
    await tester.enterText(emailField, 'testuser@example.com');

    final passwordField = find.byKey(const ValueKey('auth_password_field'));
    expect(passwordField, findsOneWidget);
    await tester.enterText(passwordField, 'secret123');

    // Submit Create Account
    final submitButton = find.byType(ElevatedButton);
    expect(submitButton, findsOneWidget);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    // Both the in-dialog error banner and floating SnackBar alert the user with the failure
    expect(
      find.textContaining('Account failed to create', skipOffstage: false),
      findsWidgets,
    );
    // User is definitely NOT authenticated or treated as created
    expect(SupabaseService.instance.isAuthenticated, isFalse);
    expect(SupabaseService.instance.currentUser, isNull);

    // Tap Close icon to dismiss dialog
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Returns cleanly to dashboard
    expect(find.text('Profile'), findsOneWidget);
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

  testWidgets('TaskTile has no conflicting swipe gestures and tested status only has delete button', (WidgetTester tester) async {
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

    // Verify Dismissible is removed so screen horizontal swipes switch tabs cleanly
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('Deleting a task shows floating undo snackbar and restoring it recovers task', (WidgetTester tester) async {
    final testProject = Project(
      id: 'p-undo-test',
      name: 'Undo Test Project',
      createdAt: DateTime.now(),
      activeTaskCount: 1,
    );

    await SupabaseService.instance.createTask(
      id: 'task-to-undo-1',
      projectId: testProject.id,
      content: 'Important idea not to lose',
      status: TaskStatus.idea,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectWorkspaceScreen(project: testProject),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Important idea not to lose'), findsOneWidget);

    // Tap Delete button
    await tester.tap(find.byTooltip('Delete'));
    await tester.pump(); // Build SnackBar into widget tree
    await tester.pump(const Duration(milliseconds: 750)); // Allow entrance animation to finish

    // Task is immediately hidden optimistically and UNDO SnackBar appears
    expect(find.text('Important idea not to lose'), findsNothing);
    expect(find.text('UNDO'), findsOneWidget);

    // Tap UNDO
    await tester.tap(find.text('UNDO'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    // Task is restored!
    expect(find.text('Important idea not to lose'), findsOneWidget);
    expect(find.text('Task restored'), findsOneWidget);
  });

  testWidgets('Quick add idea does not duplicate and clears input', (WidgetTester tester) async {
    final project = Project(
      id: 'p-quick-add',
      name: 'Quick Add Workspace',
      createdAt: DateTime.now(),
      activeTaskCount: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectWorkspaceScreen(project: project),
      ),
    );
    await tester.pumpAndSettle();

    // Find the quick-add textfield
    final inputField = find.byType(TextField);
    expect(inputField, findsOneWidget);

    // Enter a new unique idea and submit
    await tester.enterText(inputField, 'Zero duplicate unique idea');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Verify task appears exactly ONCE (no duplication)
    expect(find.text('Zero duplicate unique idea'), findsOneWidget);

    // Verify input textfield was cleared
    final textFieldWidget = tester.widget<TextField>(inputField);
    expect(textFieldWidget.controller?.text, isEmpty);
  });

  testWidgets('Signed in profile displays avatar icon on dashboard and opens sidebar on tap', (WidgetTester tester) async {
    final mockUser = User(
      id: 'user-alex-123',
      appMetadata: const {},
      userMetadata: const {
        'name': 'Alex Johnson',
        'full_name': 'Alex Johnson',
      },
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00.000Z',
      email: 'alex.johnson.developer@example.com',
    );

    // Set signed in user
    SupabaseService.instance.setMockUserForTesting(mockUser);

    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify dashboard displays avatar icon (initial 'A') instead of text or email
    expect(find.text('A'), findsOneWidget);
    expect(find.text('Alex Johnson'), findsNothing);
    expect(find.text('alex.johnson.developer@example.com'), findsNothing);

    // Tap avatar icon to open Profile & Settings sidebar
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();

    // Verify Sidebar displays user name, email and settings without clutter
    expect(find.text('Account & Settings'), findsOneWidget);
    expect(find.text('Alex Johnson'), findsOneWidget);
    expect(find.text('alex.johnson.developer@example.com'), findsWidgets);
    expect(find.text('ACCOUNT INFORMATION'), findsNothing);
    expect(find.text('User ID (UID)'), findsNothing);
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('Theme Mode'), findsOneWidget);
    expect(find.text('Backend Sync'), findsOneWidget);

    // Sign out to clean up
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    // Returns cleanly to dashboard with Profile button
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('A'), findsNothing);
  });
}
