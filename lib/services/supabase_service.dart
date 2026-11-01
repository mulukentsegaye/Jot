import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/supabase_config.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../utils/uuid.dart';

class SupabaseService {
  SupabaseService._internal();
  static final SupabaseService instance = SupabaseService._internal();

  static const String _prefUrlKey = 'tada_supabase_url';
  static const String _prefAnonKey = 'tada_supabase_anon_key';
  static const String _prefMockUserEmailKey = 'tada_mock_user_email';

  bool _initialized = false;
  bool _isPluginInitialized = false;
  String? _activeUrl;
  String? _activeAnonKey;
  User? _mockUser;
  StreamSubscription<AuthState>? _authSubscription;

  final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<User?> currentUserNotifier = ValueNotifier<User?>(null);

  bool get isInitialized => _initialized;
  String? get activeUrl => _activeUrl;
  String? get activeAnonKey => _activeAnonKey;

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
    if (!_initialized || !_isPluginInitialized || _activeUrl == null) return false;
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

  // In-memory fallback broadcast streams for offline / sandbox testing
  final StreamController<List<Project>> _localProjectsController =
      StreamController<List<Project>>.broadcast();
  final StreamController<List<TaskItem>> _localTasksController =
      StreamController<List<TaskItem>>.broadcast();

  final List<Project> _localProjects = [];
  final List<TaskItem> _localTasks = [];

  /// Initialize Supabase client:
  /// Prioritizes .env / SupabaseConfig. If configured, cleans any old mock cache
  /// and establishes a direct live connection to Supabase.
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
      } else if (effectiveUrl == null && savedUrl != null && savedUrl.isNotEmpty) {
        effectiveUrl = savedUrl;
        effectiveKey = savedKey;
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
        _seedMockData();
        _initialized = true;
        isLiveNotifier.value = false;
        debugPrint('[SupabaseService] Unconfigured credentials. Running in local scratchpad mode.');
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
        currentUserNotifier.value = data.session?.user;
      });
      debugPrint('[SupabaseService] Live Supabase connection active at $effectiveUrl');
    } catch (e) {
      debugPrint('[SupabaseService] Supabase connection error: $e');
      _isPluginInitialized = false;
      _seedMockData();
      _initialized = true;
      isLiveNotifier.value = false;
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

    final payload = <String, dynamic>{'name': trimmed};
    if (currentUser != null) {
      payload['user_id'] = currentUser!.id;
    }

    try {
      final response = await client
          .from('projects')
          .insert(payload)
          .select()
          .single();
      return Project.fromJson(response);
    } catch (e) {
      // Fallback gracefully if user_id column doesn't exist on remote table
      if (payload.containsKey('user_id')) {
        final fallback = await client
            .from('projects')
            .insert({'name': trimmed})
            .select()
            .single();
        return Project.fromJson(fallback);
      }
      rethrow;
    }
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

    // Only set as logged in if Supabase issued a valid session immediately
    // (i.e. if email confirmation is turned off in Supabase settings).
    // If confirmation is required, session is null and the user must verify their email first.
    if (response.session != null) {
      currentUserNotifier.value = response.user;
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

  /// Sign out from Supabase
  Future<void> signOut() async {
    _mockUser = null;
    currentUserNotifier.value = null;

    if (isLiveSupabase) {
      try {
        await client.auth.signOut();
      } catch (e) {
        debugPrint('[SupabaseService] Sign out error: $e');
      }
    }
  }

  /// Send password reset email via real Supabase Auth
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

  /// Verify OTP token (6-digit code) sent via email during signup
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
      throw const AuthException('Verification failed: Invalid or expired code.');
    }

    if (response.session != null) {
      currentUserNotifier.value = response.user;
    }

    return response;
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
        .order('created_at', ascending: false)
        .map((rows) => rows.map((json) => TaskItem.fromJson(json)).toList());
  }

  Stream<List<TaskItem>> streamAllTasks() {
    if (!isLiveSupabase) {
      return Stream.value(List<TaskItem>.from(_localTasks))
          .concatWith([_localTasksController.stream]);
    }

    return client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .map((rows) => rows.map((json) => TaskItem.fromJson(json)).toList());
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

    if (!isLiveSupabase) {
      final newTask = TaskItem(
        id: taskId,
        projectId: projectId,
        content: trimmed,
        status: status,
        createdAt: DateTime.now(),
      );
      _localTasks.insert(0, newTask);
      _updateLocalProjectCount(projectId);
      _emitLocalUpdates();
      return newTask;
    }

    final payload = <String, dynamic>{
      'id': taskId,
      'project_id': projectId,
      'content': trimmed,
      'status': status.value,
    };
    if (currentUser != null) {
      payload['user_id'] = currentUser!.id;
    }

    try {
      final response = await client
          .from('tasks')
          .insert(payload)
          .select()
          .single();
      return TaskItem.fromJson(response);
    } catch (e) {
      // Fallback gracefully without custom id or user_id if DB schema differs
      final fallbackPayload = <String, dynamic>{
        'project_id': projectId,
        'content': trimmed,
        'status': status.value,
      };
      if (currentUser != null) {
        fallbackPayload['user_id'] = currentUser!.id;
      }
      try {
        final fallback = await client
            .from('tasks')
            .insert(fallbackPayload)
            .select()
            .single();
        return TaskItem.fromJson(fallback);
      } catch (_) {
        final minimal = await client
            .from('tasks')
            .insert({
              'project_id': projectId,
              'content': trimmed,
              'status': status.value,
            })
            .select()
            .single();
        return TaskItem.fromJson(minimal);
      }
    }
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
