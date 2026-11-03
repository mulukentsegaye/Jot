import 'dart:io' show SocketException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tada/models/project.dart';
import 'package:tada/models/task_item.dart';
import 'package:tada/services/supabase_service.dart';
import 'package:tada/utils/error_helper.dart';
import 'package:tada/utils/uuid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('UUID Utility Tests', () {
    test('generateUuid generates valid RFC 4122 v4 UUID format', () {
      final uuidRegex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final id1 = generateUuid();
      final id2 = generateUuid();

      expect(uuidRegex.hasMatch(id1), isTrue);
      expect(uuidRegex.hasMatch(id2), isTrue);
      expect(id1, isNot(equals(id2)));
    });
  });

  group('Supabase User Constructor Check and displayName Extension', () {
    test('User can be instantiated and displayName extracts name correctly', () {
      final userWithName = User(
        id: 'mock-user-1',
        appMetadata: const {},
        userMetadata: const {'name': 'Alex Morgan'},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00.000Z',
        email: 'alex.m@example.com',
      );
      expect(userWithName.id, 'mock-user-1');
      expect(userWithName.email, 'alex.m@example.com');
      expect(userWithName.displayName, 'Alex Morgan');

      final userWithFullName = User(
        id: 'mock-user-2',
        appMetadata: const {},
        userMetadata: const {'full_name': 'Taylor Swift'},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00.000Z',
        email: 'taylor@example.com',
      );
      expect(userWithFullName.displayName, 'Taylor Swift');

      final userWithoutName = User(
        id: 'mock-user-3',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00.000Z',
        email: 'developer@tada.com',
      );
      expect(userWithoutName.displayName, 'developer');

      final userWithEmptyEmail = User(
        id: 'mock-user-4',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00.000Z',
        email: null,
      );
      expect(userWithEmptyEmail.displayName, 'User');
    });
  });
  group('Project Model Tests', () {
    test('Project fromJson and toJson serialization', () {
      final now = DateTime.now();
      final project = Project(
        id: 'p-1',
        name: 'Backend API',
        createdAt: now,
        updatedAt: now,
        isBookmarked: true,
        activeTaskCount: 3,
      );

      final json = project.toJson();
      expect(json['id'], 'p-1');
      expect(json['name'], 'Backend API');
      expect(json['is_bookmarked'], isTrue);
      expect(json['updated_at'], now.toIso8601String());

      final deserialized = Project.fromJson(json, activeTaskCount: 3);
      expect(deserialized.id, project.id);
      expect(deserialized.name, project.name);
      expect(deserialized.isBookmarked, isTrue);
      expect(deserialized.updatedAt, now);
      expect(deserialized.activeTaskCount, 3);
    });

    test('Project copyWith updates specific fields including isBookmarked and updatedAt', () {
      final now = DateTime.now();
      final project = Project(
        id: 'p-1',
        name: 'Initial Name',
        createdAt: now,
        updatedAt: now,
        isBookmarked: false,
        activeTaskCount: 1,
      );

      final later = now.add(const Duration(minutes: 5));
      final updated = project.copyWith(
        name: 'Updated Name',
        activeTaskCount: 5,
        isBookmarked: true,
        updatedAt: later,
      );
      expect(updated.name, 'Updated Name');
      expect(updated.activeTaskCount, 5);
      expect(updated.isBookmarked, isTrue);
      expect(updated.updatedAt, later);
      expect(updated.id, 'p-1');
    });
  });

  group('TaskItem Model Tests', () {
    test('TaskStatus transitions accurately', () {
      expect(TaskStatus.idea.next, TaskStatus.todo);
      expect(TaskStatus.todo.next, TaskStatus.workingOn);
      expect(TaskStatus.workingOn.next, TaskStatus.done);
      expect(TaskStatus.done.next, TaskStatus.done);

      // With testing enabled
      expect(TaskStatus.workingOn.nextWith(hasTesting: true), TaskStatus.tested);
      expect(TaskStatus.tested.nextWith(hasTesting: true), TaskStatus.done);

      // Previous / fallback transitions
      expect(TaskStatus.tested.previous(), TaskStatus.workingOn);
      expect(TaskStatus.workingOn.previous(), TaskStatus.todo);
      expect(TaskStatus.todo.previous(), TaskStatus.idea);
      expect(TaskStatus.idea.previous(), TaskStatus.idea);
      expect(TaskStatus.done.previous(), TaskStatus.tested);

      expect(TaskStatus.idea.isActive, isTrue);
      expect(TaskStatus.todo.isActive, isTrue);
      expect(TaskStatus.workingOn.isActive, isTrue);
      expect(TaskStatus.tested.isActive, isTrue);
      expect(TaskStatus.done.isActive, isFalse);

      expect(TaskStatus.done.isCompleted, isTrue);
      expect(TaskStatus.tested.isCompleted, isFalse);
      expect(TaskStatus.idea.isCompleted, isFalse);

      expect(TaskStatus.idea.hasNext, isTrue);
      expect(TaskStatus.todo.hasNext, isTrue);
      expect(TaskStatus.workingOn.hasNext, isTrue);
      expect(TaskStatus.tested.hasNext, isTrue);
      expect(TaskStatus.done.hasNext, isFalse);
    });

    test('TaskItem fromJson and toJson serialization', () {
      final now = DateTime.now();
      final task = TaskItem(
        id: 't-1',
        projectId: 'p-1',
        content: 'Write unit tests',
        status: TaskStatus.workingOn,
        createdAt: now,
      );

      final json = task.toJson();
      expect(json['id'], 't-1');
      expect(json['project_id'], 'p-1');
      expect(json['content'], 'Write unit tests');
      expect(json['status'], 'working_on');

      final deserialized = TaskItem.fromJson(json);
      expect(deserialized.id, task.id);
      expect(deserialized.status, TaskStatus.workingOn);
    });
  });

  group('WorkflowSettings Model Tests', () {
    test('WorkflowSettings default values and copyWith', () {
      const defaultSettings = WorkflowSettings();
      expect(defaultSettings.enableOverview, isFalse);
      expect(defaultSettings.enableIdea, isFalse);
      expect(defaultSettings.enableTesting, isFalse);

      final updated = defaultSettings.copyWith(
        enableOverview: true,
        enableTesting: true,
      );
      expect(updated.enableOverview, isTrue);
      expect(updated.enableIdea, isFalse);
      expect(updated.enableTesting, isTrue);
    });

    test('WorkflowSettings serialization and deserialization', () {
      const settings = WorkflowSettings(
        enableOverview: false,
        enableIdea: true,
        enableTesting: true,
      );
      final json = settings.toJson();
      expect(json['enable_overview'], isFalse);
      expect(json['enable_idea'], isTrue);
      expect(json['enable_testing'], isTrue);

      final restored = WorkflowSettings.fromJson(json);
      expect(restored, equals(settings));
    });
  });

  group('SupabaseService Local Scratchpad Tests', () {
    final service = SupabaseService.instance;

    setUp(() async {
      await service.initialize();
    });

    test('Creates and deletes projects', () async {
      final project = await service.createProject('Test Project Scratchpad');
      expect(project.name, 'Test Project Scratchpad');

      final task = await service.createTask(
        projectId: project.id,
        content: 'Initial scratchpad task',
        status: TaskStatus.idea,
      );
      expect(task.content, 'Initial scratchpad task');
      expect(task.status, TaskStatus.idea);

      // Advance task
      await service.updateTaskStatus(
        taskId: task.id,
        newStatus: TaskStatus.workingOn,
      );

      // Delete task
      await service.deleteTask(task.id);

      // Delete project
      await service.deleteProject(project.id);
    });

    test('updateWorkflowSettings auto-fallback migration when toggling off Testing or Idea', () async {
      final project = await service.createProject('Workflow Migration Test');

      // 1. Enable testing first
      await service.updateWorkflowSettings(const WorkflowSettings(
        enableOverview: true,
        enableIdea: true,
        enableTesting: true,
      ));

      final taskTesting = await service.createTask(
        projectId: project.id,
        content: 'Task in testing phase',
        status: TaskStatus.tested,
      );

      final taskIdea = await service.createTask(
        projectId: project.id,
        content: 'Task in idea phase',
        status: TaskStatus.idea,
      );

      // 2. Disable Testing -> task in tested falls back to workingOn (In Progress)
      await service.updateWorkflowSettings(const WorkflowSettings(
        enableOverview: true,
        enableIdea: true,
        enableTesting: false,
      ));

      final tasksAfterTestingOff = await service.streamTasks(project.id).first;
      final migratedTestingTask =
          tasksAfterTestingOff.firstWhere((t) => t.id == taskTesting.id);
      expect(migratedTestingTask.status, TaskStatus.workingOn);

      // 3. Disable Idea -> task in idea falls back / advances to todo
      await service.updateWorkflowSettings(const WorkflowSettings(
        enableOverview: true,
        enableIdea: false,
        enableTesting: false,
      ));

      final tasksAfterIdeaOff = await service.streamTasks(project.id).first;
      final migratedIdeaTask =
          tasksAfterIdeaOff.firstWhere((t) => t.id == taskIdea.id);
      expect(migratedIdeaTask.status, TaskStatus.todo);

      // Cleanup
      await service.deleteProject(project.id);
    });

    test('Toggles project bookmark and sorts bookmarked projects on top', () async {
      final p1 = await service.createProject('Alpha Project');
      final p2 = await service.createProject('Beta Project');

      // Initially neither is bookmarked
      expect(p1.isBookmarked, isFalse);
      expect(p2.isBookmarked, isFalse);

      // Bookmark p1
      await service.toggleProjectBookmark(p1.id);
      final projectsAfterBookmark = await service.streamProjects().first;
      final bookmarkedP1 = projectsAfterBookmark.firstWhere((p) => p.id == p1.id);
      expect(bookmarkedP1.isBookmarked, isTrue);

      // In the stream, bookmarked p1 should be ahead of unbookmarked p2
      final p1Idx = projectsAfterBookmark.indexWhere((p) => p.id == p1.id);
      final p2Idx = projectsAfterBookmark.indexWhere((p) => p.id == p2.id);
      expect(p1Idx, lessThan(p2Idx));

      // Unbookmark p1
      await service.toggleProjectBookmark(p1.id);
      final projectsAfterUnbookmark = await service.streamProjects().first;
      final unbookmarkedP1 = projectsAfterUnbookmark.firstWhere((p) => p.id == p1.id);
      expect(unbookmarkedP1.isBookmarked, isFalse);

      await service.deleteProject(p1.id);
      await service.deleteProject(p2.id);
    });

    test('Adding a task to an older project updates modified time and sorts it ahead of newer unbookmarked projects', () async {
      final olderProject = await service.createProject('Older Project');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final newerProject = await service.createProject('Newer Project');

      // Initially newerProject is ahead of olderProject
      var projects = await service.streamProjects().first;
      expect(projects.indexWhere((p) => p.id == newerProject.id),
          lessThan(projects.indexWhere((p) => p.id == olderProject.id)));

      // Now add a task to olderProject
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await service.createTask(
        projectId: olderProject.id,
        content: 'New idea on older project',
        status: TaskStatus.idea,
      );

      // olderProject should now be touched and sorted ahead of newerProject
      projects = await service.streamProjects().first;
      expect(projects.indexWhere((p) => p.id == olderProject.id),
          lessThan(projects.indexWhere((p) => p.id == newerProject.id)));

      // Bookmark newerProject -> it should move back to the top regardless of olderProject's recent modification
      await service.toggleProjectBookmark(newerProject.id);
      projects = await service.streamProjects().first;
      expect(projects.indexWhere((p) => p.id == newerProject.id),
          lessThan(projects.indexWhere((p) => p.id == olderProject.id)));

      await service.deleteProject(olderProject.id);
      await service.deleteProject(newerProject.id);
    });

    test('Auth throws informative AuthException when Supabase backend is not configured', () async {
      await service.signOut();
      expect(service.currentUser, isNull);
      expect(service.isAuthenticated, isFalse);

      // Attempting signUp without live Supabase connection throws AuthException
      expect(
        () => service.signUp(
          email: 'dev@example.com',
          password: 'password123',
        ),
        throwsA(isA<AuthException>()),
      );

      // Attempting signIn without live Supabase connection throws AuthException
      expect(
        () => service.signInWithPassword(
          email: 'dev@example.com',
          password: 'password123',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('Realtime stream emissions sync task creation and status changes', () async {
      final project = await service.createProject('Sync Test Project');

      // Listen to project tasks stream
      final taskStream = service.streamTasks(project.id);
      final emittedLists = <List<TaskItem>>[];
      final sub = taskStream.listen((tasks) {
        emittedLists.add(tasks);
      });

      // Allow initial stream emission
      await Future.delayed(const Duration(milliseconds: 50));

      // Create task
      final task = await service.createTask(
        projectId: project.id,
        content: 'Cross-platform sync task',
        status: TaskStatus.idea,
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Advance to working on
      await service.updateTaskStatus(
        taskId: task.id,
        newStatus: TaskStatus.workingOn,
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Verify task status updated in stream
      expect(emittedLists.isNotEmpty, isTrue);
      final lastEmitted = emittedLists.last;
      final found = lastEmitted.firstWhere((t) => t.id == task.id);
      expect(found.status, TaskStatus.workingOn);

      await sub.cancel();
      await service.deleteProject(project.id);
    });

    test('SyncStatusInfo state indicators, labels, and descriptive messages', () {
      final synced = SyncStatusInfo.synced();
      expect(synced.label, 'Synced');
      expect(synced.shortLabel, 'Synced');
      expect(synced.message, contains('cloud'));

      final syncing = SyncStatusInfo.syncing();
      expect(syncing.label, 'Syncing');
      expect(syncing.shortLabel, 'Syncing');
      expect(syncing.message, contains('changes'));

      final offline = SyncStatusInfo.offline(
        pendingCount: 3,
        message: '3 changes waiting to sync when reconnected.',
      );
      expect(offline.label, 'Offline (3)');
      expect(offline.shortLabel, 'Offline (3)');
      expect(offline.message, contains('waiting to sync'));

      final error = SyncStatusInfo.error(
        errorMessage: 'Connection timed out. Retrying automatically.',
      );
      expect(error.label, 'Not Synced');
      expect(error.shortLabel, 'Error');
      expect(error.message, contains('timed out'));

      final localOnly = SyncStatusInfo.localOnly();
      expect(localOnly.label, 'Local Mode');
      expect(localOnly.shortLabel, 'Local');
      expect(localOnly.message, contains('scratchpad'));
    });

    test('PendingOp serialization and deserialization roundtrip', () {
      final op = PendingOp(
        id: 'op-123',
        type: PendingOpType.createTask,
        payload: {
          'id': 'task-abc',
          'project_id': 'proj-xyz',
          'content': 'Offline created task',
          'status': 'idea',
        },
        createdAt: DateTime.utc(2026, 11, 2, 12, 0, 0),
      );

      final json = op.toJson();
      expect(json['id'], 'op-123');
      expect(json['type'], 'createTask');
      expect(json['payload']['content'], 'Offline created task');

      final deserialized = PendingOp.fromJson(json);
      expect(deserialized, isNotNull);
      expect(deserialized!.id, 'op-123');
      expect(deserialized.type, PendingOpType.createTask);
      expect(deserialized.payload['content'], 'Offline created task');
      expect(deserialized.createdAt, DateTime.utc(2026, 11, 2, 12, 0, 0));

      // Corrupted JSON returns null gracefully without crashing
      final corrupted = PendingOp.fromJson({'invalid': true});
      expect(corrupted, isNull);
    });

    test('Recycle Bin soft delete, restore, and 30-day purge', () async {
      final project = await service.createProject('Recycle Bin Project');
      final task = await service.createTask(
        projectId: project.id,
        content: 'Recycle Bin Task',
      );

      expect(service.localProjects.any((p) => p.id == project.id), isTrue);
      expect(service.localTasks.any((t) => t.id == task.id), isTrue);
      expect(service.deletedProjects.any((p) => p.id == project.id), isFalse);
      expect(service.deletedTasks.any((t) => t.id == task.id), isFalse);

      // Soft delete task
      await service.deleteTask(task.id);
      expect(service.localTasks.any((t) => t.id == task.id), isFalse);
      expect(service.deletedTasks.any((t) => t.id == task.id), isTrue);

      // Restore task
      await service.restoreTask(task.id);
      expect(service.localTasks.any((t) => t.id == task.id), isTrue);
      expect(service.deletedTasks.any((t) => t.id == task.id), isFalse);

      // Soft delete project (which also moves tasks to deleted)
      await service.deleteProject(project.id);
      expect(service.localProjects.any((p) => p.id == project.id), isFalse);
      expect(service.deletedProjects.any((p) => p.id == project.id), isTrue);

      // Restore project
      await service.restoreProject(project.id);
      expect(service.localProjects.any((p) => p.id == project.id), isTrue);
      expect(service.deletedProjects.any((p) => p.id == project.id), isFalse);

      // Permanent delete
      await service.deleteProject(project.id);
      await service.emptyRecycleBin();
      expect(service.deletedProjects.any((p) => p.id == project.id), isFalse);
      expect(service.deletedTasks.any((t) => t.id == task.id), isFalse);
    });

    test('Offline-first stream persistence retains projects and tasks in memory and streams', () async {
      // Create project while in local mode
      final p = await service.createProject('Persistent Offline Project');
      final t = await service.createTask(
        projectId: p.id,
        content: 'Offline Task 1',
        status: TaskStatus.idea,
      );

      // Verify immediately accessible via streamProjects
      final projects = await service.streamProjects().first;
      expect(projects.any((proj) => proj.id == p.id), isTrue);

      // Verify immediately accessible via streamTasks
      final tasks = await service.streamTasks(p.id).first;
      expect(tasks.any((task) => task.id == t.id), isTrue);

      // Clean up
      await service.deleteProject(p.id);
    });
  });

  group('ErrorHelper Tests', () {
    test('Describes offline and network connection errors accurately', () {
      final socketErr = const SocketException('Failed host lookup: db.supabase.co');
      expect(
        ErrorHelper.describe(socketErr),
        contains('You are currently offline'),
      );
      expect(
        ErrorHelper.describe(socketErr, action: 'sign in'),
        contains('offline. Please check your internet connection to sign in'),
      );

      final clientErr = Exception('ClientException: XMLHttpRequest error.');
      expect(
        ErrorHelper.describe(clientErr),
        contains('You are currently offline'),
      );
    });

    test('Describes Supabase AuthException errors with human-friendly guidance', () {
      final invalidLogin = const AuthException('Invalid login credentials');
      expect(
        ErrorHelper.describe(invalidLogin),
        'Incorrect email or password. Please verify your credentials and try again.',
      );

      final unconfirmed = const AuthException('Email not confirmed');
      expect(
        ErrorHelper.describe(unconfirmed),
        'Email not confirmed yet. Please click the confirmation link sent to your email before signing in.',
      );

      final alreadyExists = const AuthException('User already registered');
      expect(
        ErrorHelper.describe(alreadyExists),
        'An account with this email already exists. Please sign in instead.',
      );

      final rateLimit = const AuthException('over_email_send_rate_limit');
      expect(
        ErrorHelper.describe(rateLimit),
        'Too many attempts. Please wait a few moments before trying again.',
      );
    });

    test('Describes Postgrest database errors accurately', () {
      final duplicateKey = const PostgrestException(
        message: 'duplicate key value violates unique constraint',
      );
      expect(
        ErrorHelper.describe(duplicateKey),
        'An item with this name already exists. Please choose a different name.',
      );

      final rlsDenied = const PostgrestException(
        message: 'row-level security policy violation',
      );
      expect(
        ErrorHelper.describe(rlsDenied),
        'Permission denied. Please sign in to save changes.',
      );
    });

    test('Cleans generic exceptions into readable sentences', () {
      final generic = Exception('Failed to connect to worker thread');
      expect(
        ErrorHelper.describe(generic),
        'Failed to connect to worker thread',
      );
    });
  });
}
