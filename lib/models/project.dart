class Project {
  final String id;
  final String name;
  final DateTime createdAt;
  final int activeTaskCount;

  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    this.activeTaskCount = 0,
  });

  factory Project.fromJson(Map<String, dynamic> json, {int activeTaskCount = 0}) {
    return Project(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled Project',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      activeTaskCount: activeTaskCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Project copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    int? activeTaskCount,
  }) {
    return Project(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      activeTaskCount: activeTaskCount ?? this.activeTaskCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Project &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          activeTaskCount == other.activeTaskCount;

  @override
  int get hashCode => id.hashCode ^ name.hashCode ^ activeTaskCount.hashCode;
}
