class TodoItem {
  final int? id;
  final int? taskId; // optional link to a task
  final String title;
  final DateTime dueAt; // used for alarm
  final bool done;
  final bool isDaily; // true when this is a daily activity unrelated to goals/tasks
  final int? notificationId; // used to cancel notifications
  final int? plannedMinutes; // optional planned duration in minutes
  final String taskType; // 'normal' or 'loop'
  TodoItem({this.id, this.taskId, required this.title, required this.dueAt, this.done = false, this.isDaily = false, this.notificationId, this.plannedMinutes, this.taskType = 'normal'});


  Map<String, dynamic> toMap() => {
    'id': id,
    'task_id': taskId,
    'title': title,
    'due_at': dueAt.toIso8601String(),
    'done': done ? 1 : 0,
    'is_daily': isDaily ? 1 : 0,
    'notification_id': notificationId,
    'planned_minutes': plannedMinutes,
    'task_type': taskType,
  };


  factory TodoItem.fromMap(Map<String, dynamic> m) => TodoItem(
    id: m['id'] as int?,
    taskId: m['task_id'] as int?,
    title: m['title'] as String,
    dueAt: DateTime.parse(m['due_at'] as String),
    done: (m['done'] as int) == 1,
    isDaily: ((m['is_daily'] as int?) ?? 0) == 1,
    notificationId: m['notification_id'] as int?,
    plannedMinutes: m['planned_minutes'] as int?,
    taskType: (m['task_type'] as String?) ?? 'normal',
  );
}
