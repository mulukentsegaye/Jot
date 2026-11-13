enum TaskStatus {
  idea('idea', 'Todo'),
  workingOn('working_on', 'In Progress'),
  done('done', 'Testing'),
  tested('tested', 'Done');

  final String value;
  final String label;

  const TaskStatus(this.value, this.label);

  static TaskStatus fromString(String? val) {
    switch (val) {
      case 'working_on':
      case 'in_progress':
        return TaskStatus.workingOn;
      case 'done':
      case 'testing':
        return TaskStatus.done;
      case 'tested':
        return TaskStatus.tested;
      case 'idea':
      case 'todo':
      default:
        return TaskStatus.idea;
    }
  }

  TaskStatus get next {
    switch (this) {
      case TaskStatus.idea:
        return TaskStatus.workingOn;
      case TaskStatus.workingOn:
        return TaskStatus.done;
      case TaskStatus.done:
        return TaskStatus.tested;
      case TaskStatus.tested:
        return TaskStatus.tested;
    }
  }

  bool get hasNext => this != TaskStatus.tested;
  bool get isCompleted => this == TaskStatus.tested;
  bool get isActive => this == TaskStatus.idea || this == TaskStatus.workingOn;
}

class TaskItem {
  final String id;
  final String projectId;
  final String content;
  final TaskStatus status;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const TaskItem({
    required this.id,
    required this.projectId,
    required this.content,
    required this.status,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isDeleted => deletedAt != null;

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      content: json['content'] as String? ?? '',
      status: TaskStatus.fromString(json['status'] as String?),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(json['deleted_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'project_id': projectId,
      'content': content,
      'status': status.value,
      'created_at': createdAt.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  TaskItem copyWith({
    String? id,
    String? projectId,
    String? content,
    TaskStatus? status,
    DateTime? createdAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return TaskItem(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      content: content ?? this.content,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          projectId == other.projectId &&
          content == other.content &&
          status == other.status &&
          deletedAt == other.deletedAt;

  @override
  int get hashCode =>
      id.hashCode ^ projectId.hashCode ^ content.hashCode ^ status.hashCode ^ (deletedAt?.hashCode ?? 0);
}
