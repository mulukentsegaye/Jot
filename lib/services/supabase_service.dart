import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/supabase_config.dart';
import '../models/project.dart';
import '../models/task_item.dart';

class SupabaseService {
  SupabaseService._internal();
  static final SupabaseService instance = SupabaseService._internal();

  static const String _prefUrlKey = 'tada_supabase_url';
  static const String _prefAnonKey = 'tada_supabase_anon_key';

  bool _initialized = false;
  String? _activeUrl;
  String? _activeAnonKey;

  final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);

  bool get isInitialized => _initialized;
  String? get activeUrl => _activeUrl;
  String? get activeAnonKey => _activeAnonKey;

  bool get isLiveSupabase {
    if (!_initialized || _activeUrl == null) return false;
    return !_activeUrl!.contains('placeholder') &&
        !_activeUrl!.contains('YOUR_PROJECT_ID') &&
        !_activeUrl!.contains('your-project-id');
  }

  SupabaseClient get client {
    if (!_initialized) {
      throw StateError(
        'SupabaseService has not been initialized. Call SupabaseService.instance.initialize() first.',
      );
    }
    return Supabase.instance.client;
  }

  // In-memory fallback broadcast streams for offline / sandbox testing
  final StreamController<List<Project>> _localProjectsController =
      StreamController<List<Project>>.broadcast();
  final StreamController<List<TaskItem>> _localTasksController =
      StreamController<List<TaskItem>>.broadcast();

  final List<Project> _localProjects = [];
  final List<TaskItem> _localTasks = [];

  /// Initialize Supabase client:
  /// 1. Checks SharedPreferences for saved credentials.
  /// 2. Falls back to constants in SupabaseConfig or --dart-define.
  /// 3. If unconfigured, starts in local scratchpad mode.
  Future<void> initialize({String? url, String? anonKey}) async {
    String? effectiveUrl = url;
    String? effectiveKey = anonKey;

    try {
      final prefs = await SharedPreferences.getInstance();
      effectiveUrl ??= prefs.getString(_prefUrlKey);
      effectiveKey ??= prefs.getString(_prefAnonKey);
    } catch (e) {
      debugPrint('[SupabaseService] SharedPreferences read notice: $e');
    }

    effectiveUrl ??= SupabaseConfig.url;
    effectiveKey ??= SupabaseConfig.anonKey;

    effectiveUrl = SupabaseConfig.formatUrl(effectiveUrl);

    _activeUrl = effectiveUrl;
    _activeAnonKey = effectiveKey;

    try {
      if (effectiveUrl.isEmpty ||
          effectiveUrl.contains('YOUR_PROJECT_ID') ||
          effectiveUrl.contains('placeholder') ||
          effectiveKey.isEmpty ||
          effectiveKey == 'YOUR_SUPABASE_ANON_KEY') {
        _seedMockData();
        _initialized = true;
        isLiveNotifier.value = false;
        debugPrint('[SupabaseService] Initialized in local scratchpad mode.');
        return;
      }

      await Supabase.initialize(
        url: effectiveUrl,
        publishableKey: effectiveKey,
        realtimeClientOptions: const RealtimeClientOptions(
          eventsPerSecond: 10,
        ),
      );
      _initialized = true;
      isLiveNotifier.value = true;
      debugPrint('[SupabaseService] Connected to Supabase at $effectiveUrl');
    } catch (e) {
      debugPrint('[SupabaseService] Live Supabase connection error: $e');
      _seedMockData();
      _initialized = true;
      isLiveNotifier.value = false;
    }
  }

  /// Update credentials dynamically from within the app and reconnect
  Future<bool> updateCredentials({
    required String url,
    required String anonKey,
  }) async {
    final formattedUrl = SupabaseConfig.formatUrl(url);
    final trimmedKey = anonKey.trim();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefUrlKey, formattedUrl);
      await prefs.setString(_prefAnonKey, trimmedKey);

      await initialize(url: formattedUrl, anonKey: trimmedKey);
      return isLiveSupabase;
    } catch (e) {
      debugPrint('[SupabaseService] Failed to save credentials: $e');
      return false;
    }
  }

  void _seedMockData() {
    if (_localProjects.isEmpty) {
      final defaultProject = Project(
        id: 'p-default',
        name: 'Quick Ideas',
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        activeTaskCount: 2,
      );
      _localProjects.add(defaultProject);

      _localTasks.addAll([
        TaskItem(
          id: 't-1',
          projectId: 'p-default',
          content: 'Add high-contrast dark mode styling',
          status: TaskStatus.workingOn,
          createdAt: DateTime.now().subtract(const Duration(minutes: 4)),
        ),
        TaskItem(
          id: 't-2',
          projectId: 'p-default',
          content: 'Refactor Supabase realtime streams',
          status: TaskStatus.idea,
          createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
        ),
        TaskItem(
          id: 't-3',
          projectId: 'p-default',
          content: 'Implement adaptive keyboard shortcuts',
          status: TaskStatus.done,
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
        TaskItem(
          id: 't-4',
          projectId: 'p-default',
          content: 'Run Supabase SQL migration script',
          status: TaskStatus.tested,
          createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      ]);

      _emitLocalUpdates();
    }
  }

  void _emitLocalUpdates() {
    _localProjectsController.add(List.unmodifiable(_localProjects));
    _localTasksController.add(List.unmodifiable(_localTasks));
  }

  // ---------------------------------------------------------------------------
  // Projects CRUD & Realtime Streams
  // ---------------------------------------------------------------------------

  Stream<List<Project>> streamProjects() {
    if (!isLiveSupabase) {
      return Stream.value(List<Project>.from(_localProjects))
          .concatWith([_localProjectsController.stream]);
    }

    return client
        .from('projects')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows.map((json) => Project.fromJson(json)).toList());
  }

  Future<Project> createProject(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Project name cannot be empty');
    }

    if (!isLiveSupabase) {
      final newProject = Project(
        id: 'p-${DateTime.now().millisecondsSinceEpoch}',
        name: trimmed,
        createdAt: DateTime.now(),
        activeTaskCount: 0,
      );
      _localProjects.insert(0, newProject);
      _emitLocalUpdates();
      return newProject;
    }

    final response = await client
        .from('projects')
        .insert({'name': trimmed})
        .select()
        .single();
    return Project.fromJson(response);
  }

  Future<void> deleteProject(String projectId) async {
    if (!isLiveSupabase) {
      _localProjects.removeWhere((p) => p.id == projectId);
      _localTasks.removeWhere((t) => t.projectId == projectId);
      _emitLocalUpdates();
      return;
    }

    await client.from('projects').delete().eq('id', projectId);
  }

  // ---------------------------------------------------------------------------
  // Tasks CRUD & Realtime Streams
  // ---------------------------------------------------------------------------

  Stream<List<TaskItem>> streamTasks(String projectId) {
    if (!isLiveSupabase) {
      return Stream.value(
        _localTasks.where((t) => t.projectId == projectId).toList(),
      ).concatWith([
        _localTasksController.stream.map(
          (tasks) => tasks.where((t) => t.projectId == projectId).toList(),
        ),
      ]);
    }

    return client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .eq('project_id', projectId)
        .order('created_at', ascending: true)
        .map((rows) => rows.map((json) => TaskItem.fromJson(json)).toList());
  }

  Stream<List<TaskItem>> streamAllTasks() {
    if (!isLiveSupabase) {
      return Stream.value(List<TaskItem>.from(_localTasks))
          .concatWith([_localProjectsController.stream.map((_) => _localTasks)]);
    }

    return client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .map((rows) => rows.map((json) => TaskItem.fromJson(json)).toList());
  }

  Future<TaskItem> createTask({
    required String projectId,
    required String content,
    TaskStatus status = TaskStatus.idea,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Task content cannot be empty');
    }

    if (!isLiveSupabase) {
      final newTask = TaskItem(
        id: 't-${DateTime.now().millisecondsSinceEpoch}',
        projectId: projectId,
        content: trimmed,
        status: status,
        createdAt: DateTime.now(),
      );
      _localTasks.add(newTask);
      _updateLocalProjectCount(projectId);
      _emitLocalUpdates();
      return newTask;
    }

    final response = await client.from('tasks').insert({
      'project_id': projectId,
      'content': trimmed,
      'status': status.value,
    }).select().single();
    return TaskItem.fromJson(response);
  }

  Future<void> updateTaskStatus({
    required String taskId,
    required TaskStatus newStatus,
  }) async {
    if (!isLiveSupabase) {
      final index = _localTasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        final task = _localTasks[index];
        _localTasks[index] = task.copyWith(status: newStatus);
        _updateLocalProjectCount(task.projectId);
        _emitLocalUpdates();
      }
      return;
    }

    await client.from('tasks').update({
      'status': newStatus.value,
    }).eq('id', taskId);
  }

  Future<void> deleteTask(String taskId) async {
    if (!isLiveSupabase) {
      final index = _localTasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        final projectId = _localTasks[index].projectId;
        _localTasks.removeAt(index);
        _updateLocalProjectCount(projectId);
        _emitLocalUpdates();
      }
      return;
    }

    await client.from('tasks').delete().eq('id', taskId);
  }

  Future<void> clearTestedTasks(String projectId) async {
    if (!isLiveSupabase) {
      _localTasks.removeWhere(
        (t) => t.projectId == projectId && t.status == TaskStatus.tested,
      );
      _updateLocalProjectCount(projectId);
      _emitLocalUpdates();
      return;
    }

    await client
        .from('tasks')
        .delete()
        .eq('project_id', projectId)
        .eq('status', TaskStatus.tested.value);
  }

  void _updateLocalProjectCount(String projectId) {
    final pIndex = _localProjects.indexWhere((p) => p.id == projectId);
    if (pIndex != -1) {
      final activeCount = _localTasks
          .where((t) => t.projectId == projectId && t.status.isActive)
          .length;
      _localProjects[pIndex] =
          _localProjects[pIndex].copyWith(activeTaskCount: activeCount);
    }
  }
}

extension _ConcatStreamExtension<T> on Stream<T> {
  Stream<T> concatWith(Iterable<Stream<T>> others) {
    final controller = StreamController<T>();
    final allStreams = [this, ...others];
    var currentIndex = 0;
    StreamSubscription<T>? currentSubscription;

    void subscribeNext() {
      if (currentIndex >= allStreams.length) {
        controller.close();
        return;
      }
      currentSubscription = allStreams[currentIndex++].listen(
        controller.add,
        onError: controller.addError,
        onDone: subscribeNext,
      );
    }

    controller.onListen = subscribeNext;
    controller.onCancel = () => currentSubscription?.cancel();
    return controller.stream;
  }
}
