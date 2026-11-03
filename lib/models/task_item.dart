enum TaskStatus {
  idea('idea', 'Idea'),
  todo('todo', 'Todo'),
  workingOn('working_on', 'In Progress'),
  tested('tested', 'Testing'),
  done('done', 'Done');

  final String value;
  final String label;

  const TaskStatus(this.value, this.label);

  static TaskStatus fromString(String? val) {
    switch (val) {
      case 'todo':
        return TaskStatus.todo;
      case 'working_on':
      case 'in_progress':
        return TaskStatus.workingOn;
      case 'tested':
      case 'testing':
        return TaskStatus.tested;
      case 'done':
        return TaskStatus.done;
      case 'idea':
      default:
        return TaskStatus.idea;
    }
  }

  TaskStatus nextWith({bool hasTesting = false}) {
    switch (this) {
      case TaskStatus.idea:
        return TaskStatus.todo;
      case TaskStatus.todo:
        return TaskStatus.workingOn;
      case TaskStatus.workingOn:
        return hasTesting ? TaskStatus.tested : TaskStatus.done;
      case TaskStatus.tested:
        return TaskStatus.done;
      case TaskStatus.done:
        return TaskStatus.done;
    }
  }

  TaskStatus get next => nextWith(hasTesting: false);

  TaskStatus previous() {
    switch (this) {
      case TaskStatus.tested:
        return TaskStatus.workingOn;
      case TaskStatus.workingOn:
        return TaskStatus.todo;
      case TaskStatus.todo:
        return TaskStatus.idea;
      case TaskStatus.idea:
        return TaskStatus.idea;
      case TaskStatus.done:
        return TaskStatus.tested;
    }
  }

  bool get hasNext => this != TaskStatus.done;
  bool get isCompleted => this == TaskStatus.done;
  bool get isActive => this != TaskStatus.done;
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
