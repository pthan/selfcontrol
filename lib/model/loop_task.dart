class LoopTask {
  final int? id;
  final int? taskId; // optional link to tasks.id
  final String title;
  final double? totalWorkingHr;
  final String? goal; // optional denormalized goal title
  final String? task; // optional denormalized task title
  final DateTime startTime;
  final DateTime? endTime;
  final DateTime? expireAt; // null when isForever = true
  final bool isForever;

  LoopTask({
    this.id,
    this.taskId,
    required this.title,
    this.totalWorkingHr,
    this.goal,
    this.task,
    required this.startTime,
    this.endTime,
    this.expireAt,
    this.isForever = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'task_id': taskId,
        'title': title,
        'total_working_hr': totalWorkingHr,
        'goal': goal,
        'task': task,
        'start_time': startTime.toIso8601String(),
        'end_time': endTime?.toIso8601String(),
        'expire_at': expireAt?.toIso8601String(),
        'is_forever': isForever ? 1 : 0,
      };

  factory LoopTask.fromMap(Map<String, dynamic> m) => LoopTask(
        id: m['id'] as int?,
        taskId: m['task_id'] as int?,
        title: m['title'] as String,
        totalWorkingHr: (m['total_working_hr'] as num?)?.toDouble(),
        goal: m['goal'] as String?,
        task: m['task'] as String?,
        startTime: DateTime.parse(m['start_time'] as String),
        endTime: (m['end_time'] as String?) != null ? DateTime.parse(m['end_time'] as String) : null,
        expireAt: (m['expire_at'] as String?) != null ? DateTime.parse(m['expire_at'] as String) : null,
        isForever: ((m['is_forever'] as int?) ?? 0) == 1,
      );
}

