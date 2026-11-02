import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tada/models/project.dart';
import 'package:tada/models/task_item.dart';
import 'package:tada/models/sync_status.dart';
import 'package:tada/services/supabase_service.dart';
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
        activeTaskCount: 3,
      );

      final json = project.toJson();
      expect(json['id'], 'p-1');
      expect(json['name'], 'Backend API');

      final deserialized = Project.fromJson(json, activeTaskCount: 3);
      expect(deserialized.id, project.id);
      expect(deserialized.name, project.name);
      expect(deserialized.activeTaskCount, 3);
    });

    test('Project copyWith updates specific fields', () {
      final project = Project(
        id: 'p-1',
        name: 'Initial Name',
        createdAt: DateTime.now(),
        activeTaskCount: 1,
      );

      final updated = project.copyWith(name: 'Updated Name', activeTaskCount: 5);
      expect(updated.name, 'Updated Name');
      expect(updated.activeTaskCount, 5);
      expect(updated.id, 'p-1');
    });
  });

  group('TaskItem Model Tests', () {
    test('TaskStatus transitions accurately', () {
      expect(TaskStatus.idea.next, TaskStatus.workingOn);
      expect(TaskStatus.workingOn.next, TaskStatus.done);
      expect(TaskStatus.done.next, TaskStatus.tested);
      expect(TaskStatus.tested.next, TaskStatus.tested);

      expect(TaskStatus.idea.isActive, isTrue);
      expect(TaskStatus.workingOn.isActive, isTrue);
      expect(TaskStatus.done.isActive, isFalse);
      expect(TaskStatus.tested.isActive, isFalse);

      expect(TaskStatus.done.isCompleted, isTrue);
      expect(TaskStatus.tested.isCompleted, isTrue);
      expect(TaskStatus.idea.isCompleted, isFalse);

      expect(TaskStatus.idea.hasNext, isTrue);
      expect(TaskStatus.workingOn.hasNext, isTrue);
      expect(TaskStatus.done.hasNext, isTrue);
      expect(TaskStatus.tested.hasNext, isFalse);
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
  });
}
