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

    // Verify default tabs rendered: Todo, In Progress, Testing, Done
    expect(find.text('Todo'), findsWidgets);
    expect(find.text('In Progress'), findsWidgets);
    expect(find.text('Testing'), findsWidgets);
    expect(find.text('Done'), findsWidgets);
    expect(find.text('Idea'), findsNothing);
    expect(find.text('Overview'), findsNothing);

    // Tap on 'Todo' tab
    await tester.tap(find.text('Todo').first);
    await tester.pumpAndSettle();

    // Verify empty state is displayed
    expect(find.text('Quick-capture tasks with the input bar above'), findsOneWidget);
  });

  testWidgets('TaskTile has no conflicting swipe gestures and completed status only has delete button', (WidgetTester tester) async {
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
    expect(find.byTooltip('Mark Done'), findsNothing);
    expect(find.byTooltip('Advance to Tested'), findsNothing);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);

    // Verify only manual Delete button is present
    expect(find.byTooltip('Delete'), findsOneWidget);

    // Verify Dismissible is removed so screen horizontal swipes switch tabs cleanly
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('TaskTile action buttons breathe with compact spacing and leave ample room for text on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    bool advanced = false;
    bool finished = false;
    bool deleted = false;

    final task = TaskItem(
      id: 't-active-1',
      projectId: 'p-test',
      content: 'This is a longer task description to verify that texts have large room on narrow phone screens',
      status: TaskStatus.idea,
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TaskTile(
              task: task,
              onAdvance: (_) => advanced = true,
              onFinish: (_) => finished = true,
              onDelete: (_) => deleted = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify long text is rendered without overflow
    expect(
      find.text('This is a longer task description to verify that texts have large room on narrow phone screens'),
      findsOneWidget,
    );

    // Verify all 3 action buttons exist
    final advanceButton = find.byTooltip('Advance to In Progress');
    final finishButton = find.byTooltip('Mark Done');
    final deleteButton = find.byTooltip('Delete');

    expect(advanceButton, findsOneWidget);
    expect(finishButton, findsOneWidget);
    expect(deleteButton, findsOneWidget);

    // Verify callbacks
    await tester.tap(advanceButton);
    expect(advanced, isTrue);

    await tester.tap(finishButton);
    expect(finished, isTrue);

    await tester.tap(deleteButton);
    expect(deleted, isTrue);

    // Verify distance between buttons is compact and breathable (~34px center-to-center)
    final advanceCenter = tester.getCenter(advanceButton);
    final finishCenter = tester.getCenter(finishButton);
    final deleteCenter = tester.getCenter(deleteButton);

    final advanceToFinishDistance = (finishCenter.dx - advanceCenter.dx).abs();
    final finishToDeleteDistance = (deleteCenter.dx - finishCenter.dx).abs();

    expect(advanceToFinishDistance, lessThanOrEqualTo(38.0));
    expect(advanceToFinishDistance, greaterThanOrEqualTo(28.0));
    expect(finishToDeleteDistance, lessThanOrEqualTo(38.0));
    expect(finishToDeleteDistance, greaterThanOrEqualTo(28.0));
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
      content: 'Important task not to lose',
      status: TaskStatus.idea,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectWorkspaceScreen(project: testProject),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Important task not to lose'), findsOneWidget);

    // Tap Delete button
    await tester.tap(find.byTooltip('Delete'));
    await tester.pump(); // Build SnackBar into widget tree
    await tester.pump(const Duration(milliseconds: 750)); // Allow entrance animation to finish

    // Task is immediately hidden optimistically and UNDO SnackBar appears
    expect(find.text('Important task not to lose'), findsNothing);
    expect(find.text('UNDO'), findsOneWidget);

    // Tap UNDO
    await tester.tap(find.text('UNDO'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    // Task is restored!
    expect(find.text('Important task not to lose'), findsOneWidget);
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

  testWidgets('SyncButton renders states (synced, syncing with spinner, offline, error)', (WidgetTester tester) async {
    final service = SupabaseService.instance;

    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // 1. Synced state: green indicator dot and "Synced"
    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.synced,
        label: 'Synced',
        message: 'All changes are synced with the cloud.',
      ),
    );
    await tester.pump();
    expect(find.text('Synced'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 2. Syncing state: clean minimalist indicator dot and "Syncing"
    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.syncing,
        label: 'Syncing',
        message: 'Syncing changes with cloud...',
      ),
    );
    await tester.pump();
    expect(find.text('Syncing'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 3. Offline state: amber dot and "Offline (2)"
    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.offline,
        label: 'Offline (2)',
        pendingCount: 2,
        message: '2 changes saved locally on device. Will sync when reconnected.',
      ),
    );
    await tester.pump();
    expect(find.text('Offline (2)'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 4. Error state: red dot and "Not Synced"
    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.error,
        label: 'Not Synced',
        message: 'Connection timed out. Retrying automatically.',
      ),
    );
    await tester.pump();
    expect(find.text('Not Synced'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Reset status to localOnly for cleanup
    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.localOnly,
        label: 'Local Mode',
        message: 'Running in local scratchpad mode on device only.',
      ),
    );
    await tester.pump();
  });

  testWidgets('SyncButton tap triggers sync and displays descriptive feedback snackbar', (WidgetTester tester) async {
    final service = SupabaseService.instance;

    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    service.setSyncStatusForTesting(
      const SyncStatusInfo(
        state: SyncState.synced,
        label: 'Synced',
        message: 'All changes are synced with the cloud.',
      ),
    );
    await tester.pump();

    // Tap sync button
    final syncButtonFinder = find.byKey(const ValueKey('sync_button')).first;
    expect(syncButtonFinder, findsOneWidget);
    await tester.tap(syncButtonFinder);
    await tester.pump();

    // Verify feedback SnackBar appears
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('DashboardScreen pull-to-refresh activates RefreshIndicator with spinner', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify RefreshIndicator exists
    final refreshFinder = find.byType(RefreshIndicator);
    expect(refreshFinder, findsOneWidget);

    // Pull down the screen
    await tester.fling(refreshFinder, const Offset(0.0, 300.0), 1000.0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Let the refresh complete
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Header and projects remain active
    expect(find.text('Projects'), findsOneWidget);
  });

  testWidgets('Project card three-dot options menu supports renaming and delete confirmation', (WidgetTester tester) async {
    final service = SupabaseService.instance;
    await service.createProject('Project To Be Confirmed');

    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify project is visible on dashboard
    expect(find.text('Project To Be Confirmed'), findsOneWidget);

    // Open project options three-dot menu
    final optionsButton = find.byTooltip('Project options');
    expect(optionsButton, findsWidgets);
    await tester.tap(optionsButton.first);
    await tester.pumpAndSettle();

    // Verify popup menu options appear (Open, Rename, Delete) and bookmark is removed from menu
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Pin to top'), findsNothing);
    expect(find.text('Unpin from top'), findsNothing);

    // Tap Delete from menu
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Verify confirmation dialog is displayed
    expect(find.text('Delete "Project To Be Confirmed"?'), findsOneWidget);
    expect(
      find.text('Are you sure you want to delete this project and all its tasks? This action cannot be undone.'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);

    // Tap Cancel -> project is NOT deleted
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Project To Be Confirmed'), findsOneWidget);

    // Open options again and delete
    await tester.tap(find.byTooltip('Project options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();

    // Verify project was deleted and success alert displayed
    expect(find.text('Project "Project To Be Confirmed" deleted'), findsOneWidget);
  });

  testWidgets('NewProjectCard displays descriptive alert when submitting empty project name', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Tap "New Project" card
    await tester.tap(find.text('New Project'));
    await tester.pumpAndSettle();

    // Tap "Create" button while field is blank
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    // Verify descriptive alert is shown
    expect(
      find.text('Please enter a project name before saving.'),
      findsOneWidget,
    );
  });

  testWidgets('DashboardScreen renders on compact phone without overflow and labels projects correctly', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify it uses "projects" and NEVER "folders"
    expect(find.textContaining('folder'), findsNothing);
    expect(find.textContaining('project'), findsWidgets);

    // Verify projects header row and subtitle are present without overflow
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Instant capture scratchpads for your coding tasks'), findsOneWidget);
  });

  testWidgets('ProjectWorkspaceScreen top bar renders with SafeArea padding and does not overflow on small phones', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final project = Project(
      id: 'p-mobile-test',
      name: 'Very Long Mobile Project Name That Could Overflow If Unbounded',
      createdAt: DateTime.now(),
      activeTaskCount: 3,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProjectWorkspaceScreen(project: project),
      ),
    );
    await tester.pumpAndSettle();

    // Verify project name renders cleanly in top bar
    expect(find.text('Very Long Mobile Project Name That Could Overflow If Unbounded'), findsOneWidget);
    expect(find.textContaining('active'), findsOneWidget);

    // Verify back icon is present
    expect(find.byTooltip('Back to projects'), findsOneWidget);
    // Verify sync button is NOT on workspace screen (kept exclusively on home page)
    expect(find.byKey(const ValueKey('sync_button')), findsNothing);

    // Verify quick add bar renders hint
    expect(find.text('Add a task...'), findsOneWidget);
  });

  testWidgets('Dashboard displays bookmark button next to three dot options and allows pinning project', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Create a project
    final service = SupabaseService.instance;
    final proj = await service.createProject('Bookmark Test Project');
    await tester.pumpAndSettle();

    // Verify project is visible on dashboard
    expect(find.text('Bookmark Test Project'), findsOneWidget);

    // Verify bookmark icon button is next to three-dot options
    final bookmarkBtn = find.byTooltip('Bookmark (pin to top)');
    expect(bookmarkBtn, findsOneWidget);

    // Tap bookmark button
    await tester.tap(bookmarkBtn);
    await tester.pumpAndSettle();

    // Verify pinned state changes to unpin tooltip and PINNED text is NOT displayed
    expect(find.byTooltip('Unpin project'), findsOneWidget);
    expect(find.text('PINNED'), findsNothing);

    // Tap to unpin
    await tester.tap(find.byTooltip('Unpin project'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Bookmark (pin to top)'), findsOneWidget);
    expect(find.text('PINNED'), findsNothing);
    await service.deleteProject(proj.id);
    await tester.pumpAndSettle();
  });
}
