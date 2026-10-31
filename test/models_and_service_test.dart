import 'package:flutter_test/flutter_test.dart';
import 'package:tada/models/project.dart';
import 'package:tada/models/task_item.dart';
import 'package:tada/services/supabase_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
  });
}
