class Task {
  final int? id;
  final int goalId;
  final String title;
  final String? note; // description
  final bool isDone;
  final double? plannedHours;
  Task({this.id, required this.goalId, required this.title, this.note, this.isDone = false, this.plannedHours});


  Map<String, dynamic> toMap() => {
    'id': id,
    'goal_id': goalId,
    'title': title,
    'note': note,
    'is_done': isDone ? 1 : 0,
    'planned_hours': plannedHours,
  };


  factory Task.fromMap(Map<String, dynamic> m) => Task(
    id: m['id'] as int?,
    goalId: m['goal_id'] as int,
    title: m['title'] as String,
    note: m['note'] as String?,
    isDone: ((m['is_done'] as int?) ?? 0) == 1,
    plannedHours: (m['planned_hours'] as num?)?.toDouble(),
  );
}
