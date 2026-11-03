import 'package:flutter/foundation.dart';

/// User-configurable workflow preferences controlling optional tabs and pipeline phases.
@immutable
class WorkflowSettings {
  final bool enableOverview;
  final bool enableIdea;
  final bool enableTesting;

  const WorkflowSettings({
    this.enableOverview = false,
    this.enableIdea = false,
    this.enableTesting = false,
  });

  WorkflowSettings copyWith({
    bool? enableOverview,
    bool? enableIdea,
    bool? enableTesting,
  }) {
    return WorkflowSettings(
      enableOverview: enableOverview ?? this.enableOverview,
      enableIdea: enableIdea ?? this.enableIdea,
      enableTesting: enableTesting ?? this.enableTesting,
    );
  }

  Map<String, dynamic> toJson() => {
        'enable_overview': enableOverview,
        'enable_idea': enableIdea,
        'enable_testing': enableTesting,
      };

  factory WorkflowSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const WorkflowSettings();
    return WorkflowSettings(
      enableOverview: json['enable_overview'] as bool? ?? false,
      enableIdea: json['enable_idea'] as bool? ?? false,
      enableTesting: json['enable_testing'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkflowSettings &&
          runtimeType == other.runtimeType &&
          enableOverview == other.enableOverview &&
          enableIdea == other.enableIdea &&
          enableTesting == other.enableTesting;

  @override
  int get hashCode =>
      enableOverview.hashCode ^ enableIdea.hashCode ^ enableTesting.hashCode;
}
