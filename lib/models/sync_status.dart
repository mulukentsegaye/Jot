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
  deleteProject,
  createTask,
  updateTaskStatus,
  deleteTask,
}

/// A recorded offline operation to be synchronized when network connectivity is re-established.
class PendingOp {
  final String id;
  final PendingOpType type;
  final Map<String, dynamic> payload;
  final DateTime timestamp;

  PendingOp({
    required this.id,
    required this.type,
    required this.payload,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'payload': payload,
        'timestamp': timestamp.toIso8601String(),
      };

  factory PendingOp.fromJson(Map<String, dynamic> json) => PendingOp(
        id: json['id'] as String,
        type: PendingOpType.values.byName(json['type'] as String),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        timestamp: DateTime.parse(json['timestamp'] as String),
      );
}
