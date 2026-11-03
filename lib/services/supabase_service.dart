import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/supabase_config.dart';
import '../models/project.dart';
import '../models/sync_status.dart';
import '../models/task_item.dart';
import '../models/workflow_settings.dart';
import '../utils/uuid.dart';

export '../models/sync_status.dart';
export '../models/workflow_settings.dart';

class SupabaseService {
  SupabaseService._internal();
  static final SupabaseService instance = SupabaseService._internal();

  static const String _prefUrlKey = 'tada_supabase_url';
  static const String _prefAnonKey = 'tada_supabase_anon_key';
  static const String _prefMockUserEmailKey = 'tada_mock_user_email';
  static const String _prefOfflineProjectsKey = 'tada_offline_projects_v2';
  static const String _prefOfflineTasksKey = 'tada_offline_tasks_v2';
  static const String _prefOfflinePendingOpsKey = 'tada_offline_pending_ops_v2';
  static const String _prefLastSyncedTimeKey = 'tada_last_synced_time_v2';
  static const String _prefWorkflowSettingsKey = 'tada_workflow_settings_v1';

  bool _initialized = false;
  bool _isPluginInitialized = false;
  String? _activeUrl;
  String? _activeAnonKey;
  User? _mockUser;
  StreamSubscription<AuthState>? _authSubscription;
  DateTime? _lastSyncedAt;
  bool _isSyncing = false;

  final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<User?> currentUserNotifier = ValueNotifier<User?>(null);
  final ValueNotifier<WorkflowSettings> workflowSettingsNotifier =
      ValueNotifier<WorkflowSettings>(const WorkflowSettings());
  final ValueNotifier<SyncStatusInfo> syncStatusNotifier =
      ValueNotifier<SyncStatusInfo>(
    const SyncStatusInfo(
      state: SyncState.localOnly,
      label: 'Local Mode',
      message: 'Running in local scratchpad mode.',
    ),
  );

  bool get isInitialized => _initialized;
  String? get activeUrl => _activeUrl;
  String? get activeAnonKey => _activeAnonKey;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  User? get currentUser {
    if (isLiveSupabase) {
      try {
        return client.auth.currentUser;
      } catch (_) {
        return null;
      }
    }
    return _mockUser;
  }

  bool get isAuthenticated => currentUser != null;

  bool get isLiveSupabase {
    if (!_initialized || !_isPluginInitialized || _activeUrl == null) {
      return false;
    }
    final url = _activeUrl!.trim();
    return url.isNotEmpty &&
        url.startsWith('https://') &&
        !url.contains('placeholder') &&
        !url.contains('YOUR_PROJECT_ID') &&
        !url.contains('your-project-id');
  }

  SupabaseClient get client {
    if (!_initialized || !_isPluginInitialized) {
      throw StateError(
        'SupabaseService has not been initialized with live credentials.',
      );
    }
    return Supabase.instance.client;
  }

  // Local persistent memory collections (single source of truth for UI)
  final StreamController<List<Project>> _localProjectsController =
      StreamController<List<Project>>.broadcast();
  final StreamController<List<TaskItem>> _localTasksController =
      StreamController<List<TaskItem>>.broadcast();
  final StreamController<List<Project>> _deletedProjectsController =
      StreamController<List<Project>>.broadcast();
  final StreamController<List<TaskItem>> _deletedTasksController =
      StreamController<List<TaskItem>>.broadcast();

  final List<Project> _localProjects = [];
  final List<TaskItem> _localTasks = [];
  final List<PendingOp> _pendingOps = [];

  List<Project> get localProjects =>
      List.unmodifiable(_localProjects.where((p) => !p.isDeleted));
  List<TaskItem> get localTasks =>
      List.unmodifiable(_localTasks.where((t) => !t.isDeleted));
  List<Project> get deletedProjects =>
      List.unmodifiable(_localProjects.where((p) => p.isDeleted).toList()
        ..sort((a, b) => (b.deletedAt ?? b.createdAt).compareTo(a.deletedAt ?? a.createdAt)));
  List<TaskItem> get deletedTasks =>
      List.unmodifiable(_localTasks.where((t) => t.isDeleted).toList()
        ..sort((a, b) => (b.deletedAt ?? b.createdAt).compareTo(a.deletedAt ?? a.createdAt)));

  /// Initialize Supabase client and load persistent offline cache.
  Future<void> initialize({String? url, String? anonKey}) async {
    String? effectiveUrl = url;
    String? effectiveKey = anonKey;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefUrlKey);
      final savedKey = prefs.getString(_prefAnonKey);

      // Clean out stale placeholders from previous versions if present
      if (savedUrl != null &&
          (savedUrl.contains('placeholder') ||
              savedUrl.contains('YOUR_PROJECT_ID') ||
              savedUrl.contains('your-project-id'))) {
        await prefs.remove(_prefUrlKey);
        await prefs.remove(_prefAnonKey);
        await prefs.remove(_prefMockUserEmailKey);
      } else if (effectiveUrl == null &&
          savedUrl != null &&
          savedUrl.isNotEmpty) {
        effectiveUrl = savedUrl;
        effectiveKey = savedKey;
      }

      // Load persistent offline projects
      final projectsJson = prefs.getString(_prefOfflineProjectsKey);
      if (projectsJson != null && projectsJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(projectsJson) as List;
          _localProjects.clear();
          _localProjects.addAll(
            decoded.map((j) => Project.fromJson(Map<String, dynamic>.from(j))),
          );
        } catch (e) {
          debugPrint('[SupabaseService] Error loading cached projects: $e');
        }
      }

      // Load persistent offline tasks
      final tasksJson = prefs.getString(_prefOfflineTasksKey);
      if (tasksJson != null && tasksJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(tasksJson) as List;
          _localTasks.clear();
          _localTasks.addAll(
            decoded.map((j) => TaskItem.fromJson(Map<String, dynamic>.from(j))),
          );
        } catch (e) {
          debugPrint('[SupabaseService] Error loading cached tasks: $e');
        }
      }

      // Load persistent offline pending operations
      final opsJson = prefs.getString(_prefOfflinePendingOpsKey);
      if (opsJson != null && opsJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(opsJson) as List;
          _pendingOps.clear();
          _pendingOps.addAll(
            decoded
                .map<PendingOp?>((j) => PendingOp.fromJson(j))
                .whereType<PendingOp>(),
          );
        } catch (e) {
          debugPrint('[SupabaseService] Error loading pending ops: $e');
        }
      }

      // Load last synced timestamp
      final lastSyncStr = prefs.getString(_prefLastSyncedTimeKey);
      if (lastSyncStr != null) {
        _lastSyncedAt = DateTime.tryParse(lastSyncStr);
      }

      // Load workflow settings
      final workflowJson = prefs.getString(_prefWorkflowSettingsKey);
      if (workflowJson != null && workflowJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(workflowJson) as Map<String, dynamic>;
          workflowSettingsNotifier.value = WorkflowSettings.fromJson(decoded);
        } catch (e) {
          debugPrint('[SupabaseService] Error loading workflow settings: $e');
        }
      }
    } catch (e) {
      debugPrint('[SupabaseService] SharedPreferences notice: $e');
    }

    // SupabaseConfig (.env) takes priority over unconfigured settings
    if (effectiveUrl == null || effectiveUrl.isEmpty) {
      effectiveUrl = SupabaseConfig.url;
    }
    if (effectiveKey == null || effectiveKey.isEmpty) {
      effectiveKey = SupabaseConfig.anonKey;
    }

    effectiveUrl = SupabaseConfig.formatUrl(effectiveUrl);

    _activeUrl = effectiveUrl;
    _activeAnonKey = effectiveKey;

    await _authSubscription?.cancel();
    _authSubscription = null;

    // Sort local projects (bookmarked first, then modified first)
    _sortProjects();

    // Emit local state
    _emitLocalUpdates();

    try {
      if (effectiveUrl.isEmpty ||
          effectiveUrl.contains('YOUR_PROJECT_ID') ||
          effectiveUrl.contains('your-project-id') ||
          effectiveUrl.contains('placeholder') ||
          effectiveKey.isEmpty ||
          effectiveKey == 'YOUR_SUPABASE_ANON_KEY' ||
          effectiveKey == 'your-anon-key-here' ||
          effectiveKey == 'placeholder-anon-key') {
        _isPluginInitialized = false;
        _initialized = true;
        isLiveNotifier.value = false;
        _setSyncStatus(
          const SyncStatusInfo(
            state: SyncState.localOnly,
            label: 'Local Mode',
            message: 'Running in local scratchpad mode.',
          ),
        );
        debugPrint(
          '[SupabaseService] Unconfigured credentials. Running in local scratchpad mode.',
        );
        return;
      }

      await Supabase.initialize(
        url: effectiveUrl,
        publishableKey: effectiveKey,
        realtimeClientOptions: const RealtimeClientOptions(
          eventsPerSecond: 10,
        ),
      );
      _isPluginInitialized = true;
      _initialized = true;
      isLiveNotifier.value = true;
      currentUserNotifier.value = client.auth.currentUser;
      _authSubscription = client.auth.onAuthStateChange.listen((data) {
        final previousUser = currentUserNotifier.value;
        final newUser = data.session?.user;
        currentUserNotifier.value = newUser;

        if (newUser != null && (previousUser == null || newUser.id != previousUser.id)) {
          // A user just signed in: clear local guest data and sync this user's cloud data
          _localProjects.clear();
          _localTasks.clear();
          _pendingOps.clear();
          _emitLocalUpdates();
          unawaited(sync());
        } else if (newUser == null && previousUser != null) {
          // User signed out: clear user data from memory and storage
          unawaited(signOut());
        }
      });
      debugPrint('[SupabaseService] Live Supabase connection active at $effectiveUrl');

      if (currentUser != null) {
        // Initial synchronization attempt for signed in user
        _setSyncStatus(
          SyncStatusInfo(
            state: SyncState.syncing,
            label: 'Syncing',
            message: 'Synchronizing with cloud...',
            pendingCount: _pendingOps.length,
            lastSyncedAt: _lastSyncedAt,
          ),
        );
        unawaited(sync());
      } else {
        // Not signed in: operate strictly as local scratchpad
        _setSyncStatus(
          const SyncStatusInfo(
            state: SyncState.localOnly,
            label: 'Local Mode',
            message: 'Running in local scratchpad mode.',
          ),
        );
      }
    } catch (e) {
      debugPrint('[SupabaseService] Supabase connection error: $e');
      _isPluginInitialized = false;
      _initialized = true;
      isLiveNotifier.value = false;
      _setSyncStatus(
        SyncStatusInfo(
          state: SyncState.offline,
          label: _pendingOps.isNotEmpty
              ? 'Offline (${_pendingOps.length})'
              : 'Offline',
          message: 'Working offline. Scratchpads saved locally on device.',
          pendingCount: _pendingOps.length,
          lastSyncedAt: _lastSyncedAt,
        ),
      );
    }
  }

  void _emitLocalUpdates() {
    _purgeLocalExpiredItems();
    _localProjectsController.add(localProjects);
    _localTasksController.add(localTasks);
    _deletedProjectsController.add(deletedProjects);
    _deletedTasksController.add(deletedTasks);
  }

  void _setSyncStatus(SyncStatusInfo status) {
    syncStatusNotifier.value = status;
  }

  Future<void> _persistLocalProjects() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr =
          jsonEncode(_localProjects.map((p) => p.toJson()).toList());
      await prefs.setString(_prefOfflineProjectsKey, jsonStr);
    } catch (e) {
      debugPrint('[SupabaseService] Error persisting projects: $e');
    }
  }

  Future<void> _persistLocalTasks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_localTasks.map((t) => t.toJson()).toList());
      await prefs.setString(_prefOfflineTasksKey, jsonStr);
    } catch (e) {
      debugPrint('[SupabaseService] Error persisting tasks: $e');
    }
  }

  Future<void> _persistPendingOps() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_pendingOps.map((op) => op.toJson()).toList());
      await prefs.setString(_prefOfflinePendingOpsKey, jsonStr);
    } catch (e) {
      debugPrint('[SupabaseService] Error persisting pending ops: $e');
    }
  }

  void _addPendingOp(PendingOp op) {
    _pendingOps.add(op);
    unawaited(_persistPendingOps());
  }

  // ---------------------------------------------------------------------------
  // Sync Engine & Offline-First Synchronization
  // ---------------------------------------------------------------------------

  bool _isDefinitiveOffline(Object error) {
    if (error is SocketException) {
      final msg = error.message.toLowerCase();
      final osMsg = error.osError?.message.toLowerCase() ?? '';
      if (msg.contains('failed host lookup') ||
          msg.contains('network is unreachable') ||
          msg.contains('no route to host') ||
          osMsg.contains('network is unreachable') ||
          osMsg.contains('no route to host')) {
        return true;
      }
    }
    final str = error.toString().toLowerCase();
    return str.contains('failed host lookup') ||
        str.contains('no address associated with hostname') ||
        str.contains('network is unreachable') ||
        str.contains('network unreachable') ||
        str.contains('no route to host');
  }

  bool _isNetworkError(Object error) {
    if (error is SocketException || error is TimeoutException) return true;
    final str = error.toString().toLowerCase();
    return str.contains('socketexception') ||
        str.contains('timeoutexception') ||
        str.contains('failed host lookup') ||
        str.contains('network is unreachable') ||
        str.contains('connection refused') ||
        str.contains('connection reset') ||
        str.contains('connection timed out') ||
        str.contains('clientexception') ||
        str.contains('xmlhttprequest error') ||
        str.contains('handshakeexception') ||
        str.contains('software caused connection abort') ||
        str.contains('no address associated with hostname');
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }

  /// Synchronizes local scratchpads with the Supabase cloud backend.
  /// Seamlessly handles offline execution, queued mutations, and pulling remote updates.
  Future<void> sync({bool isManual = false}) async {
    if (!isLiveSupabase) {
      _setSyncStatus(
        SyncStatusInfo(
          state: SyncState.localOnly,
          label: 'Local Mode',
          message: 'Running in local scratchpad mode.',
          pendingCount: 0,
          lastSyncedAt: _lastSyncedAt,
        ),
      );
      return;
    }

    // Cloud sync strictly requires an authenticated user session
    if (currentUser == null) {
      _setSyncStatus(
        SyncStatusInfo(
          state: SyncState.localOnly,
          label: 'Local Mode',
          message: isManual
              ? 'Local scratchpad. Sign in to your account to sync with cloud.'
              : 'Local scratchpad. Sign in to sync across devices.',
          pendingCount: 0,
          lastSyncedAt: _lastSyncedAt,
        ),
      );
      return;
    }

    if (_isSyncing) return;
    _isSyncing = true;

    _setSyncStatus(
      SyncStatusInfo(
        state: SyncState.syncing,
        label: 'Syncing',
        message: isManual
            ? 'Synchronizing scratchpad with cloud...'
            : 'Background sync in progress...',
        pendingCount: _pendingOps.length,
        lastSyncedAt: _lastSyncedAt,
      ),
    );

    try {
      // 1. Flush pending offline mutations directly
      await _flushPendingOpsInternal();

      // 2. Fetch latest projects and tasks for authenticated user with generous timeout for slow networks
      const networkTimeout = Duration(seconds: 45);

      final remoteProjectsRes = await client
          .from('projects')
          .select()
          .eq('user_id', currentUser!.id)
          .order('created_at', ascending: false)
          .timeout(networkTimeout);

      final remoteTasksRes = await client
          .from('tasks')
          .select()
          .eq('user_id', currentUser!.id)
          .order('created_at', ascending: false)
          .timeout(networkTimeout);

      final remoteProjects = (remoteProjectsRes as List)
          .map((j) => Project.fromJson(Map<String, dynamic>.from(j)))
          .toList();

      final remoteTasks = (remoteTasksRes as List)
          .map((j) => TaskItem.fromJson(Map<String, dynamic>.from(j)))
          .toList();

      // 3. Merge remote data with local cache without losing local-only edits
      _mergeRemoteData(remoteProjects, remoteTasks);

      // 4. Persist merged data to local storage
      await _persistLocalProjects();
      await _persistLocalTasks();
      _emitLocalUpdates();

      _lastSyncedAt = DateTime.now();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefLastSyncedTimeKey,
          _lastSyncedAt!.toIso8601String(),
        );
      } catch (_) {}

      _setSyncStatus(
        SyncStatusInfo(
          state: SyncState.synced,
          label: 'Synced',
          message:
              'All scratchpads synced with cloud (${_formatTime(_lastSyncedAt!)})',
          lastSyncedAt: _lastSyncedAt,
          pendingCount: 0,
        ),
      );
    } catch (e) {
      if (_isDefinitiveOffline(e)) {
        // Only set offline when there is definitively no internet connection
        debugPrint('[SupabaseService] Offline condition detected: $e');
        final pendingMsg = _pendingOps.isNotEmpty
            ? 'No internet connection (${_pendingOps.length} change(s) saved locally)'
            : 'No internet connection. Scratchpads saved locally on device.';
        _setSyncStatus(
          SyncStatusInfo(
            state: SyncState.offline,
            label: _pendingOps.isNotEmpty
                ? 'Offline (${_pendingOps.length})'
                : 'Offline',
            message: pendingMsg,
            lastSyncedAt: _lastSyncedAt,
            pendingCount: _pendingOps.length,
          ),
        );
      } else if (_isNetworkError(e)) {
        // Slow internet / latency / high latency timeout: stay in Syncing... with spinner
        debugPrint('[SupabaseService] Slow connection: $e');
        _setSyncStatus(
          SyncStatusInfo(
            state: SyncState.syncing,
            label: 'Syncing',
            message: _pendingOps.isNotEmpty
                ? 'Syncing on slow network... ${_pendingOps.length} change(s) pending'
                : 'Syncing on slow network... retrying automatically',
            lastSyncedAt: _lastSyncedAt,
            pendingCount: _pendingOps.length,
          ),
        );
      } else {
        final errText = e.toString().replaceAll('Exception: ', '').trim();
        debugPrint('[SupabaseService] Sync error: $errText');
        _setSyncStatus(
          SyncStatusInfo(
            state: SyncState.error,
            label: 'Not Synced',
            message: 'Could not sync with cloud: $errText. Tap to retry.',
            lastSyncedAt: _lastSyncedAt,
            pendingCount: _pendingOps.length,
            errorMessage: errText,
          ),
        );
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _flushPendingOps() async {
    if (!isLiveSupabase || _pendingOps.isEmpty) return;
    try {
      await sync();
    } catch (_) {}
  }

  Future<void> _flushPendingOpsInternal() async {
    if (_pendingOps.isEmpty || currentUser == null) return;

    final opsToProcess = List<PendingOp>.from(_pendingOps);
    for (final op in opsToProcess) {
      try {
        switch (op.type) {
          case PendingOpType.createProject:
            final payload = Map<String, dynamic>.from(op.payload);
            payload['user_id'] = currentUser!.id;
            await client.from('projects').insert(payload);
            break;
          case PendingOpType.updateProject:
            final updateFields = Map<String, dynamic>.from(op.payload)..remove('id');
            await client
                .from('projects')
                .update(updateFields)
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.softDeleteProject:
            await client
                .from('projects')
                .update({'deleted_at': op.payload['deleted_at']})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.restoreProject:
            await client
                .from('projects')
                .update({'deleted_at': null})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.permanentDeleteProject:
          case PendingOpType.deleteProject:
            await client
                .from('projects')
                .delete()
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.createTask:
            final payload = Map<String, dynamic>.from(op.payload);
            payload['user_id'] = currentUser!.id;
            await client.from('tasks').insert(payload);
            break;
          case PendingOpType.updateTaskStatus:
            await client
                .from('tasks')
                .update({'status': op.payload['status']})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.updateTaskContent:
            await client
                .from('tasks')
                .update({'content': op.payload['content']})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.softDeleteTask:
            await client
                .from('tasks')
                .update({'deleted_at': op.payload['deleted_at']})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.restoreTask:
            await client
                .from('tasks')
                .update({'deleted_at': null})
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
          case PendingOpType.permanentDeleteTask:
          case PendingOpType.deleteTask:
            await client
                .from('tasks')
                .delete()
                .eq('id', op.payload['id'])
                .eq('user_id', currentUser!.id);
            break;
        }
        _pendingOps.removeWhere((o) => o.id == op.id && o.type == op.type);
        await _persistPendingOps();
      } catch (e) {
        if (_isNetworkError(e)) {
          rethrow;
        }
        debugPrint('[SupabaseService] Permanent op failure, clearing: $e');
        _pendingOps.removeWhere((o) => o.id == op.id && o.type == op.type);
        await _persistPendingOps();
      }
    }
  }

  void _mergeRemoteData(
    List<Project> remoteProjects,
    List<TaskItem> remoteTasks,
  ) {
    final pendingCreateProjectIds = _pendingOps
        .where((op) => op.type == PendingOpType.createProject)
        .map((op) => op.id)
        .toSet();

    final pendingDeleteProjectIds = _pendingOps
        .where((op) =>
            op.type == PendingOpType.permanentDeleteProject ||
            op.type == PendingOpType.deleteProject)
        .map((op) => op.id)
        .toSet();

    final pendingCreateTaskIds = _pendingOps
        .where((op) => op.type == PendingOpType.createTask)
        .map((op) => op.id)
        .toSet();

    final pendingDeleteTaskIds = _pendingOps
        .where((op) =>
            op.type == PendingOpType.permanentDeleteTask ||
            op.type == PendingOpType.deleteTask)
        .map((op) => op.id)
        .toSet();

    // 1. Merge Projects
    final Map<String, Project> projectMap = {};
    for (final p in remoteProjects) {
      if (!pendingDeleteProjectIds.contains(p.id)) {
        var merged = p;
        final updateOps = _pendingOps.where(
          (op) => op.id == p.id && op.type == PendingOpType.updateProject,
        );
        for (final updateOp in updateOps) {
          if (updateOp.payload.containsKey('name')) {
            merged = merged.copyWith(name: updateOp.payload['name'] as String);
          }
          if (updateOp.payload.containsKey('is_bookmarked')) {
            merged = merged.copyWith(
              isBookmarked: updateOp.payload['is_bookmarked'] as bool,
            );
          }
          if (updateOp.payload.containsKey('updated_at')) {
            final dt = DateTime.tryParse(updateOp.payload['updated_at'] as String);
            if (dt != null) merged = merged.copyWith(updatedAt: dt);
          }
        }
        final softDelOp = _pendingOps.lastWhere(
          (op) => op.id == p.id && (op.type == PendingOpType.softDeleteProject || op.type == PendingOpType.restoreProject),
          orElse: () => PendingOp(id: '', type: PendingOpType.createProject, payload: {}, timestamp: DateTime(0)),
        );
        if (softDelOp.id.isNotEmpty) {
          if (softDelOp.type == PendingOpType.softDeleteProject && softDelOp.payload.containsKey('deleted_at')) {
            final dt = DateTime.tryParse(softDelOp.payload['deleted_at'] as String);
            merged = merged.copyWith(deletedAt: dt);
          } else if (softDelOp.type == PendingOpType.restoreProject) {
            merged = merged.copyWith(clearDeletedAt: true);
          }
        }
        projectMap[p.id] = merged;
      }
    }
    for (final p in _localProjects) {
      if (pendingCreateProjectIds.contains(p.id) &&
          !pendingDeleteProjectIds.contains(p.id)) {
        projectMap[p.id] = p;
      }
    }
    _localProjects.clear();
    _localProjects.addAll(projectMap.values);

    // 2. Merge Tasks
    final Map<String, TaskItem> taskMap = {};
    for (final t in remoteTasks) {
      if (!pendingDeleteTaskIds.contains(t.id)) {
        // Apply status override if pending
        final statusOp = _pendingOps.lastWhere(
          (op) =>
              op.id == t.id && op.type == PendingOpType.updateTaskStatus,
          orElse: () => PendingOp(
            id: '',
            type: PendingOpType.updateTaskStatus,
            payload: {},
            timestamp: DateTime(0),
          ),
        );
        // Apply content override if pending
        final contentOp = _pendingOps.lastWhere(
          (op) =>
              op.id == t.id && op.type == PendingOpType.updateTaskContent,
          orElse: () => PendingOp(
            id: '',
            type: PendingOpType.updateTaskContent,
            payload: {},
            timestamp: DateTime(0),
          ),
        );

        var merged = t;
        if (statusOp.id.isNotEmpty && statusOp.payload.containsKey('status')) {
          merged = merged.copyWith(
            status: TaskStatus.fromString(statusOp.payload['status']),
          );
        }
        if (contentOp.id.isNotEmpty && contentOp.payload.containsKey('content')) {
          merged = merged.copyWith(
            content: contentOp.payload['content'],
          );
        }
        final taskSoftDelOp = _pendingOps.lastWhere(
          (op) => op.id == t.id && (op.type == PendingOpType.softDeleteTask || op.type == PendingOpType.restoreTask),
          orElse: () => PendingOp(id: '', type: PendingOpType.createTask, payload: {}, timestamp: DateTime(0)),
        );
        if (taskSoftDelOp.id.isNotEmpty) {
          if (taskSoftDelOp.type == PendingOpType.softDeleteTask && taskSoftDelOp.payload.containsKey('deleted_at')) {
            final dt = DateTime.tryParse(taskSoftDelOp.payload['deleted_at'] as String);
            merged = merged.copyWith(deletedAt: dt);
          } else if (taskSoftDelOp.type == PendingOpType.restoreTask) {
            merged = merged.copyWith(clearDeletedAt: true);
          }
        }
        taskMap[t.id] = merged;
      }
    }
    for (final t in _localTasks) {
      if (pendingCreateTaskIds.contains(t.id) &&
          !pendingDeleteTaskIds.contains(t.id)) {
        taskMap[t.id] = t;
      }
    }
    _localTasks.clear();
    _localTasks.addAll(taskMap.values);
    _localTasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    // Recalculate active counts
    for (int i = 0; i < _localProjects.length; i++) {
      final pid = _localProjects[i].id;
      final activeCount = _localTasks
          .where((t) => t.projectId == pid && t.status.isActive && !t.isDeleted)
          .length;
      _localProjects[i] =
          _localProjects[i].copyWith(activeTaskCount: activeCount);
    }
    _sortProjects();
  }

  // ---------------------------------------------------------------------------
  // Projects CRUD & Offline-First Streams
  // ---------------------------------------------------------------------------

  Stream<List<Project>> streamDeletedProjects() {
    return Stream.value(deletedProjects)
        .concatWith([_deletedProjectsController.stream]);
  }

  Stream<List<TaskItem>> streamDeletedTasks() {
    return Stream.value(deletedTasks)
        .concatWith([_deletedTasksController.stream]);
  }

  Stream<List<Project>> streamProjects() {
    return Stream.value(localProjects)
        .concatWith([_localProjectsController.stream]);
  }

  Future<Project> createProject(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Project name cannot be empty');
    }

    final projectId = generateUuid();
    final now = DateTime.now();
    final newProject = Project(
      id: projectId,
      name: trimmed,
      createdAt: now,
      updatedAt: now,
      isBookmarked: false,
      activeTaskCount: 0,
    );

    _localProjects.add(newProject);
    _sortProjects();
    await _persistLocalProjects();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      final payload = <String, dynamic>{
        'id': projectId,
        'name': trimmed,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'is_bookmarked': false,
        'user_id': currentUser!.id,
      };
      _addPendingOp(
        PendingOp(
          id: projectId,
          type: PendingOpType.createProject,
          payload: payload,
          timestamp: now,
        ),
      );
      unawaited(_flushPendingOps());
    }

    return newProject;
  }

  Future<void> updateProject({
    required String projectId,
    required String newName,
  }) =>
      renameProject(projectId, newName);

  Future<void> renameProject(String projectId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Project name cannot be empty');
    }

    final index = _localProjects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final now = DateTime.now();
      _localProjects[index] = _localProjects[index].copyWith(
        name: trimmed,
        updatedAt: now,
      );
      _sortProjects();
      await _persistLocalProjects();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      final createOpIndex = _pendingOps.indexWhere(
        (op) => op.id == projectId && op.type == PendingOpType.createProject,
      );
      if (createOpIndex != -1) {
        _pendingOps[createOpIndex].payload['name'] = trimmed;
        await _persistPendingOps();
      } else {
        _addPendingOp(
          PendingOp(
            id: projectId,
            type: PendingOpType.updateProject,
            payload: {
              'id': projectId,
              'name': trimmed,
              'updated_at': DateTime.now().toIso8601String(),
            },
            timestamp: DateTime.now(),
          ),
        );
      }
      unawaited(_flushPendingOps());
    }
  }

  Future<void> toggleProjectBookmark(String projectId) async {
    final index = _localProjects.indexWhere((p) => p.id == projectId);
    if (index == -1) return;

    final current = _localProjects[index];
    final updated = current.copyWith(isBookmarked: !current.isBookmarked);
    _localProjects[index] = updated;
    _sortProjects();
    await _persistLocalProjects();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      _addPendingOp(
        PendingOp(
          id: projectId,
          type: PendingOpType.updateProject,
          payload: {
            'id': projectId,
            'is_bookmarked': updated.isBookmarked,
          },
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> deleteProject(String projectId) async {
    final now = DateTime.now();
    final pIndex = _localProjects.indexWhere((p) => p.id == projectId);
    if (pIndex != -1) {
      _localProjects[pIndex] = _localProjects[pIndex].copyWith(deletedAt: now);
    }
    for (int i = 0; i < _localTasks.length; i++) {
      if (_localTasks[i].projectId == projectId) {
        _localTasks[i] = _localTasks[i].copyWith(deletedAt: now);
      }
    }
    await _persistLocalProjects();
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      _addPendingOp(
        PendingOp(
          id: projectId,
          type: PendingOpType.softDeleteProject,
          payload: {'id': projectId, 'deleted_at': now.toIso8601String()},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> restoreProject(String projectId) async {
    final pIndex = _localProjects.indexWhere((p) => p.id == projectId);
    if (pIndex != -1) {
      _localProjects[pIndex] = _localProjects[pIndex].copyWith(clearDeletedAt: true);
    }
    for (int i = 0; i < _localTasks.length; i++) {
      if (_localTasks[i].projectId == projectId) {
        _localTasks[i] = _localTasks[i].copyWith(clearDeletedAt: true);
      }
    }
    _updateLocalProjectCount(projectId);
    await _persistLocalProjects();
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      _addPendingOp(
        PendingOp(
          id: projectId,
          type: PendingOpType.restoreProject,
          payload: {'id': projectId},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> permanentDeleteProject(String projectId) async {
    _localProjects.removeWhere((p) => p.id == projectId);
    _localTasks.removeWhere((t) => t.projectId == projectId);
    await _persistLocalProjects();
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      _pendingOps.removeWhere(
        (op) =>
            op.id == projectId ||
            (op.payload.containsKey('project_id') &&
                op.payload['project_id'] == projectId),
      );
      _addPendingOp(
        PendingOp(
          id: projectId,
          type: PendingOpType.permanentDeleteProject,
          payload: {'id': projectId},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  // ---------------------------------------------------------------------------
  // Tasks CRUD & Offline-First Streams
  // ---------------------------------------------------------------------------

  Stream<List<TaskItem>> streamTasks(String projectId) {
    return Stream.value(
      List<TaskItem>.unmodifiable(
        _localTasks.where((t) => t.projectId == projectId && !t.isDeleted).toList(),
      ),
    ).concatWith([
      _localTasksController.stream.map(
        (tasks) => tasks.where((t) => t.projectId == projectId && !t.isDeleted).toList(),
      ),
    ]);
  }

  Stream<List<TaskItem>> streamAllTasks() {
    return Stream.value(localTasks)
        .concatWith([_localTasksController.stream]);
  }

  Future<TaskItem> createTask({
    String? id,
    required String projectId,
    required String content,
    TaskStatus status = TaskStatus.idea,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Task content cannot be empty');
    }

    final taskId = id ?? generateUuid();
    final newTask = TaskItem(
      id: taskId,
      projectId: projectId,
      content: trimmed,
      status: status,
      createdAt: DateTime.now(),
    );

    final existingIndex = _localTasks.indexWhere((t) => t.id == taskId);
    if (existingIndex != -1) {
      _localTasks[existingIndex] = newTask;
    } else {
      _localTasks.insert(0, newTask);
    }
    _updateLocalProjectCount(projectId);
    _touchProjectModified(projectId);
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      final payload = <String, dynamic>{
        'id': taskId,
        'project_id': projectId,
        'content': trimmed,
        'status': status.value,
        'user_id': currentUser!.id,
      };
      _addPendingOp(
        PendingOp(
          id: taskId,
          type: PendingOpType.createTask,
          payload: payload,
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }

    return newTask;
  }

  Future<void> updateWorkflowSettings(WorkflowSettings newSettings) async {
    final old = workflowSettingsNotifier.value;
    workflowSettingsNotifier.value = newSettings;

    // Persist to SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefWorkflowSettingsKey,
        jsonEncode(newSettings.toJson()),
      );
    } catch (e) {
      debugPrint('[SupabaseService] Error saving workflow settings: $e');
    }

    // Auto-migrate tasks if an active phase was toggled OFF:
    // 1. If Testing was turned OFF, tasks in testing fall back to previous phase: workingOn (In Progress)
    if (old.enableTesting && !newSettings.enableTesting) {
      final testingTasks =
          _localTasks.where((t) => t.status == TaskStatus.tested).toList();
      for (final t in testingTasks) {
        await updateTaskStatus(taskId: t.id, newStatus: TaskStatus.workingOn);
      }
    }

    // 2. If Idea was turned OFF, tasks in idea fall back / advance to Todo
    if (old.enableIdea && !newSettings.enableIdea) {
      final ideaTasks =
          _localTasks.where((t) => t.status == TaskStatus.idea).toList();
      for (final t in ideaTasks) {
        await updateTaskStatus(taskId: t.id, newStatus: TaskStatus.todo);
      }
    }
  }

  Future<void> updateTaskStatus({
    required String taskId,
    required TaskStatus newStatus,
  }) async {
    final index = _localTasks.indexWhere((t) => t.id == taskId);
    if (index != -1) {
      final task = _localTasks[index];
      _localTasks[index] = task.copyWith(status: newStatus);
      _updateLocalProjectCount(task.projectId);
      _touchProjectModified(task.projectId);
      await _persistLocalTasks();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      final createOpIndex = _pendingOps.indexWhere(
        (op) => op.id == taskId && op.type == PendingOpType.createTask,
      );
      if (createOpIndex != -1) {
        _pendingOps[createOpIndex].payload['status'] = newStatus.value;
        await _persistPendingOps();
      } else {
        _addPendingOp(
          PendingOp(
            id: taskId,
            type: PendingOpType.updateTaskStatus,
            payload: {'id': taskId, 'status': newStatus.value},
            timestamp: DateTime.now(),
          ),
        );
      }
      unawaited(_flushPendingOps());
    }
  }

  Future<void> updateTaskContent({
    required String taskId,
    required String newContent,
  }) async {
    final trimmed = newContent.trim();
    if (trimmed.isEmpty) return;

    final index = _localTasks.indexWhere((t) => t.id == taskId);
    if (index != -1) {
      final task = _localTasks[index];
      _localTasks[index] = task.copyWith(content: trimmed);
      _touchProjectModified(task.projectId);
      await _persistLocalTasks();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      final createOpIndex = _pendingOps.indexWhere(
        (op) => op.id == taskId && op.type == PendingOpType.createTask,
      );
      if (createOpIndex != -1) {
        _pendingOps[createOpIndex].payload['content'] = trimmed;
        await _persistPendingOps();
      } else {
        _addPendingOp(
          PendingOp(
            id: taskId,
            type: PendingOpType.updateTaskContent,
            payload: {'id': taskId, 'content': trimmed},
            timestamp: DateTime.now(),
          ),
        );
      }
      unawaited(_flushPendingOps());
    }
  }

  Future<void> deleteTask(String taskId) async {
    final now = DateTime.now();
    final index = _localTasks.indexWhere((t) => t.id == taskId);
    if (index != -1) {
      final projectId = _localTasks[index].projectId;
      _localTasks[index] = _localTasks[index].copyWith(deletedAt: now);
      _updateLocalProjectCount(projectId);
      _touchProjectModified(projectId);
      await _persistLocalTasks();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      _addPendingOp(
        PendingOp(
          id: taskId,
          type: PendingOpType.softDeleteTask,
          payload: {'id': taskId, 'deleted_at': now.toIso8601String()},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> restoreTask(String taskId) async {
    final index = _localTasks.indexWhere((t) => t.id == taskId);
    if (index != -1) {
      final projectId = _localTasks[index].projectId;
      _localTasks[index] = _localTasks[index].copyWith(clearDeletedAt: true);
      _updateLocalProjectCount(projectId);
      _touchProjectModified(projectId);
      await _persistLocalTasks();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      _addPendingOp(
        PendingOp(
          id: taskId,
          type: PendingOpType.restoreTask,
          payload: {'id': taskId},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> permanentDeleteTask(String taskId) async {
    final index = _localTasks.indexWhere((t) => t.id == taskId);
    if (index != -1) {
      final projectId = _localTasks[index].projectId;
      _localTasks.removeAt(index);
      _updateLocalProjectCount(projectId);
      _touchProjectModified(projectId);
      await _persistLocalTasks();
      _emitLocalUpdates();
    }

    if (isLiveSupabase && currentUser != null) {
      _pendingOps.removeWhere((op) => op.id == taskId);
      _addPendingOp(
        PendingOp(
          id: taskId,
          type: PendingOpType.permanentDeleteTask,
          payload: {'id': taskId},
          timestamp: DateTime.now(),
        ),
      );
      unawaited(_flushPendingOps());
    }
  }

  Future<void> emptyRecycleBin() async {
    final delProjIds = _localProjects.where((p) => p.isDeleted).map((p) => p.id).toList();
    final delTaskIds = _localTasks.where((t) => t.isDeleted).map((t) => t.id).toList();

    _localProjects.removeWhere((p) => p.isDeleted);
    _localTasks.removeWhere((t) => t.isDeleted);
    await _persistLocalProjects();
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      for (final pid in delProjIds) {
        _pendingOps.removeWhere((op) => op.id == pid);
        _addPendingOp(
          PendingOp(
            id: pid,
            type: PendingOpType.permanentDeleteProject,
            payload: {'id': pid},
            timestamp: DateTime.now(),
          ),
        );
      }
      for (final tid in delTaskIds) {
        _pendingOps.removeWhere((op) => op.id == tid);
        _addPendingOp(
          PendingOp(
            id: tid,
            type: PendingOpType.permanentDeleteTask,
            payload: {'id': tid},
            timestamp: DateTime.now(),
          ),
        );
      }
      unawaited(_flushPendingOps());
    }
  }

  Future<void> clearTestedTasks(String projectId) async {
    final testedTasks = _localTasks
        .where((t) => t.projectId == projectId && t.status == TaskStatus.tested)
        .toList();
    _localTasks.removeWhere(
      (t) => t.projectId == projectId && t.status == TaskStatus.tested,
    );
    _updateLocalProjectCount(projectId);
    await _persistLocalTasks();
    _emitLocalUpdates();

    if (isLiveSupabase && currentUser != null) {
      for (final t in testedTasks) {
        final wasPendingCreate = _pendingOps.any(
          (op) => op.id == t.id && op.type == PendingOpType.createTask,
        );
        _pendingOps.removeWhere((op) => op.id == t.id);
        if (!wasPendingCreate) {
          _addPendingOp(
            PendingOp(
              id: t.id,
              type: PendingOpType.deleteTask,
              payload: {'id': t.id},
              timestamp: DateTime.now(),
            ),
          );
        }
      }
      await _persistPendingOps();
      unawaited(_flushPendingOps());
    }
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


  void _purgeLocalExpiredItems() {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    _localProjects.removeWhere((p) => p.isDeleted && p.deletedAt != null && p.deletedAt!.isBefore(cutoff));
    _localTasks.removeWhere((t) => t.isDeleted && t.deletedAt != null && t.deletedAt!.isBefore(cutoff));
  }

  void _touchProjectModified(String projectId) {
    final pIndex = _localProjects.indexWhere((p) => p.id == projectId);
    if (pIndex != -1) {
      final now = DateTime.now();
      _localProjects[pIndex] = _localProjects[pIndex].copyWith(updatedAt: now);
      _sortProjects();
      unawaited(_persistLocalProjects());
    }
  }

  void _sortProjects() {
    _localProjects.sort((a, b) {
      if (a.isBookmarked != b.isBookmarked) {
        return a.isBookmarked ? -1 : 1;
      }
      final aMod = _getProjectEffectiveModified(a.id, a.updatedAt);
      final bMod = _getProjectEffectiveModified(b.id, b.updatedAt);
      final comp = bMod.compareTo(aMod);
      if (comp != 0) return comp;
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  DateTime _getProjectEffectiveModified(
    String projectId,
    DateTime projectUpdatedAt,
  ) {
    DateTime latest = projectUpdatedAt;
    for (final task in _localTasks) {
      if (task.projectId == projectId) {
        if (task.createdAt.isAfter(latest)) {
          latest = task.createdAt;
        }
      }
    }
    return latest;
  }

  // ---------------------------------------------------------------------------
  // Real Supabase Authentication
  // ---------------------------------------------------------------------------

  /// Real Supabase sign in with email and password
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw ArgumentError('Please enter a valid email address.');
    }
    if (password.length < 6) {
      throw ArgumentError('Password must be at least 6 characters.');
    }

    if (!isLiveSupabase) {
      throw const AuthException(
        'Cannot reach live Supabase backend. Please verify your internet connection and .env configuration.',
      );
    }

    final response = await client.auth.signInWithPassword(
      email: cleanEmail,
      password: password,
    );
    currentUserNotifier.value = response.user;
    // Clear local guest scratchpad before pulling user's cloud data
    _localProjects.clear();
    _localTasks.clear();
    _pendingOps.clear();
    _emitLocalUpdates();
    // Trigger sync for authenticated user
    unawaited(sync());
    return response;
  }

  /// Real Supabase sign up with email, password, and optional display name.
  /// Sends verification email via Supabase Auth when email confirmation is active.
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    String? name,
  }) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw ArgumentError('Please enter a valid email address.');
    }
    if (password.length < 6) {
      throw ArgumentError('Password must be at least 6 characters.');
    }

    if (!isLiveSupabase) {
      throw const AuthException(
        'Cannot reach live Supabase backend. Please verify your internet connection and .env configuration.',
      );
    }

    final trimmedName = name?.trim();
    final metadata = <String, dynamic>{};
    if (trimmedName != null && trimmedName.isNotEmpty) {
      metadata['name'] = trimmedName;
      metadata['full_name'] = trimmedName;
    }

    final response = await client.auth.signUp(
      email: cleanEmail,
      password: password,
      data: metadata.isNotEmpty ? metadata : null,
    );

    // If an account already exists with this email, Supabase returns a user with empty identities list
    if (response.user != null &&
        response.user!.identities != null &&
        response.user!.identities!.isEmpty) {
      throw const AuthException(
        'An account with this email already exists. Please sign in instead.',
      );
    }

    if (response.user == null) {
      throw const AuthException(
        'Account failed to create. No user profile returned by the authentication server.',
      );
    }

    if (response.session != null) {
      currentUserNotifier.value = response.user;
      _localProjects.clear();
      _localTasks.clear();
      _pendingOps.clear();
      _emitLocalUpdates();
      unawaited(sync());
    }

    return response;
  }

  /// Updates current user's display name in Supabase user metadata
  Future<User?> updateDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return currentUser;

    if (!isLiveSupabase) {
      if (_mockUser != null) {
        final existingMeta =
            Map<String, dynamic>.from(_mockUser!.userMetadata ?? {});
        existingMeta['name'] = trimmed;
        existingMeta['full_name'] = trimmed;
        _mockUser = User(
          id: _mockUser!.id,
          appMetadata: _mockUser!.appMetadata,
          userMetadata: existingMeta,
          aud: _mockUser!.aud,
          createdAt: _mockUser!.createdAt,
          email: _mockUser!.email,
        );
        currentUserNotifier.value = _mockUser;
      }
      return currentUser;
    }

    final response = await client.auth.updateUser(
      UserAttributes(
        data: {'name': trimmed, 'full_name': trimmed},
      ),
    );
    if (response.user != null) {
      currentUserNotifier.value = response.user;
    }
    return response.user;
  }

  @visibleForTesting
  void setMockUserForTesting(User? user) {
    _mockUser = user;
    currentUserNotifier.value = user;
  }

  @visibleForTesting
  void setSyncStatusForTesting(SyncStatusInfo status) {
    syncStatusNotifier.value = status;
  }

  /// Sign out from Supabase
  Future<void> signOut() async {
    _mockUser = null;
    currentUserNotifier.value = null;

    // Clear local data so previous account data is never exposed to guest/next user
    _localProjects.clear();
    _localTasks.clear();
    _pendingOps.clear();
    _lastSyncedAt = null;

    await _persistLocalProjects();
    await _persistLocalTasks();
    await _persistPendingOps();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefLastSyncedTimeKey);
    } catch (_) {}
    _emitLocalUpdates();

    _setSyncStatus(
      const SyncStatusInfo(
        state: SyncState.localOnly,
        label: 'Local Mode',
        message: 'Signed out. Operating in local scratchpad mode.',
      ),
    );

    if (isLiveSupabase) {
      try {
        await client.auth.signOut();
      } catch (e) {
        debugPrint('[SupabaseService] Sign out error: $e');
      }
    }
  }

  /// Sends a password recovery email to the user
  Future<void> resetPasswordForEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw ArgumentError('Please enter a valid email address.');
    }

    if (!isLiveSupabase) {
      throw const AuthException(
        'Cannot reach live Supabase backend. Please check your .env configuration.',
      );
    }

    await client.auth.resetPasswordForEmail(cleanEmail);
  }

  /// Resends signup confirmation email to the specified address
  Future<void> resendConfirmationEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw ArgumentError('Please enter a valid email address.');
    }

    if (!isLiveSupabase) {
      throw const AuthException(
        'Cannot reach live Supabase backend. Please check your .env configuration.',
      );
    }

    await client.auth.resend(
      type: OtpType.signup,
      email: cleanEmail,
    );
  }

  /// Verifies a 6-digit confirmation OTP code for signup verification
  Future<AuthResponse> verifyEmailOtp({
    required String email,
    required String token,
  }) async {
    final cleanEmail = email.trim();
    final cleanToken = token.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw ArgumentError('Please enter a valid email address.');
    }
    if (cleanToken.isEmpty) {
      throw ArgumentError('Please enter the verification code.');
    }

    if (!isLiveSupabase) {
      throw const AuthException(
        'Cannot reach live Supabase backend. Please check your .env configuration.',
      );
    }

    final response = await client.auth.verifyOTP(
      type: OtpType.signup,
      token: cleanToken,
      email: cleanEmail,
    );

    if (response.user == null) {
      throw const AuthException(
        'Verification failed: Invalid or expired code.',
      );
    }

    if (response.session != null) {
      currentUserNotifier.value = response.user;
      _localProjects.clear();
      _localTasks.clear();
      _pendingOps.clear();
      _emitLocalUpdates();
      unawaited(sync());
    }

    return response;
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

/// Convenience extension on Supabase [User] to resolve a clean display name
extension UserExtension on User {
  String get displayName {
    final meta = userMetadata;
    if (meta != null) {
      final name = meta['name'] ?? meta['full_name'] ?? meta['display_name'];
      if (name is String && name.trim().isNotEmpty) {
        return name.trim();
      }
    }
    if (email != null && email!.isNotEmpty) {
      final parts = email!.split('@');
      if (parts.isNotEmpty && parts.first.isNotEmpty) {
        return parts.first;
      }
      return email!;
    }
    return 'User';
  }
}
