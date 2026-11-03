class Project {
  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isBookmarked;
  final int activeTaskCount;
  final DateTime? deletedAt;

  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    DateTime? updatedAt,
    this.isBookmarked = false,
    this.activeTaskCount = 0,
    this.deletedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  bool get isDeleted => deletedAt != null;

  factory Project.fromJson(Map<String, dynamic> json, {int activeTaskCount = 0}) {
    final created = json['created_at'] != null
        ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
        : DateTime.now();
    final updated = json['updated_at'] != null
        ? DateTime.tryParse(json['updated_at'] as String) ?? created
        : created;
    final deleted = json['deleted_at'] != null
        ? DateTime.tryParse(json['deleted_at'] as String)
        : null;

    return Project(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled Project',
      createdAt: created,
      updatedAt: updated,
      isBookmarked: json['is_bookmarked'] == true || json['is_bookmarked'] == 1,
      activeTaskCount: activeTaskCount,
      deletedAt: deleted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'is_bookmarked': isBookmarked,
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  Project copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isBookmarked,
    int? activeTaskCount,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Project(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      activeTaskCount: activeTaskCount ?? this.activeTaskCount,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Project &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          isBookmarked == other.isBookmarked &&
          activeTaskCount == other.activeTaskCount &&
          deletedAt == other.deletedAt;

  @override
  int get hashCode =>
      id.hashCode ^
      name.hashCode ^
      isBookmarked.hashCode ^
      activeTaskCount.hashCode ^
      (deletedAt?.hashCode ?? 0);
}
