// ignore_for_file: prefer_initializing_formals
import 'package:flutter/foundation.dart';

/// Represents the discrete synchronization states of the application.
enum SyncState {
  synced,
  syncing,
  offline,
  error,
  localOnly,
}

/// Rich status payload describing the sync condition for UI presentation.
@immutable
class SyncStatusInfo {
  final SyncState state;
  final String label;
  final String message;
  final DateTime? lastSyncedAt;
  final int pendingCount;
  final String? errorMessage;

  const SyncStatusInfo({
    required this.state,
    required this.label,
    required this.message,
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.errorMessage,
  });

  factory SyncStatusInfo.synced({DateTime? lastSyncedAt, String? message}) =>
      SyncStatusInfo(
        state: SyncState.synced,
        label: 'Synced',
        message: message ?? 'All changes are synced with the cloud.',
        lastSyncedAt: lastSyncedAt,
      );

  factory SyncStatusInfo.syncing({String? message}) => SyncStatusInfo(
        state: SyncState.syncing,
        label: 'Syncing',
        message: message ?? 'Syncing changes with Supabase...',
      );

  factory SyncStatusInfo.offline({int pendingCount = 0, String? message}) =>
      SyncStatusInfo(
        state: SyncState.offline,
        label: pendingCount > 0 ? 'Offline ($pendingCount)' : 'Offline',
        message: message ??
            (pendingCount > 0
                ? '$pendingCount changes waiting to sync when reconnected.'
                : 'Offline. Working with local scratchpad.'),
        pendingCount: pendingCount,
      );

  factory SyncStatusInfo.error({String? errorMessage, String? message}) =>
      SyncStatusInfo(
        state: SyncState.error,
        label: 'Not Synced',
        message: message ??
            errorMessage ??
            'Sync error. Operating in offline mode.',
        errorMessage: errorMessage,
      );

  factory SyncStatusInfo.localOnly() => const SyncStatusInfo(
        state: SyncState.localOnly,
        label: 'Local Mode',
        message: 'Running in local scratchpad mode (saved on device only).',
      );

  String get shortLabel {
    switch (state) {
      case SyncState.synced:
        return 'Synced';
      case SyncState.syncing:
        return 'Syncing';
      case SyncState.offline:
        return pendingCount > 0 ? 'Offline ($pendingCount)' : 'Offline';
      case SyncState.error:
        return 'Error';
      case SyncState.localOnly:
        return 'Local';
    }
  }

  bool get isSyncing => state == SyncState.syncing;
  bool get isSynced => state == SyncState.synced;
  bool get isOffline => state == SyncState.offline;
  bool get isError => state == SyncState.error;
  bool get isLocalOnly => state == SyncState.localOnly;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncStatusInfo &&
          runtimeType == other.runtimeType &&
          state == other.state &&
          label == other.label &&
          message == other.message &&
          pendingCount == other.pendingCount &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode =>
      state.hashCode ^
      label.hashCode ^
      message.hashCode ^
      pendingCount.hashCode ^
      (errorMessage?.hashCode ?? 0);
}

/// Types of pending mutations that can be queued while offline.
enum PendingOpType {
  createProject,
  updateProject,
  softDeleteProject,
  restoreProject,
  permanentDeleteProject,
  deleteProject,
  createTask,
  updateTaskStatus,
  updateTaskContent,
  softDeleteTask,
  restoreTask,
  permanentDeleteTask,
  deleteTask,
}

/// A recorded offline operation to be synchronized when network connectivity is re-established.
class PendingOp {
  final String id;
  final PendingOpType type;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  DateTime get timestamp => createdAt;

  PendingOp({
    required this.id,
    required this.type,
    required this.payload,
    DateTime? createdAt,
    DateTime? timestamp,
  }) : createdAt = createdAt ?? timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'payload': payload,
        'created_at': createdAt.toIso8601String(),
        'timestamp': createdAt.toIso8601String(),
      };

  static PendingOp? fromJson(dynamic json) {
    if (json is! Map) return null;
    try {
      final id = json['id'] as String?;
      final typeStr = json['type'] as String?;
      final payload = json['payload'];
      if (id == null || typeStr == null || payload is! Map) {
        return null;
      }
      final type = PendingOpType.values.firstWhere(
        (e) => e.name == typeStr,
        orElse: () => throw ArgumentError('Unknown type: $typeStr'),
      );
      final rawTime = json['created_at'] ?? json['timestamp'];
      final createdAt = rawTime != null
          ? DateTime.tryParse(rawTime.toString()) ?? DateTime.now()
          : DateTime.now();

      return PendingOp(
        id: id,
        type: type,
        payload: Map<String, dynamic>.from(payload),
        createdAt: createdAt,
      );
    } catch (_) {
      return null;
    }
  }
}
