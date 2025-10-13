class ProgressLog {
  final int? id;
  final int taskId;
  final DateTime date;
  final double hours; // hours invested
  final String? remark;
  ProgressLog({this.id, required this.taskId, required this.date, required this.hours, this.remark});


  Map<String, dynamic> toMap() => {
    'id': id,
    'task_id': taskId,
    'date': date.toIso8601String(),
    'hours': hours,
    'remark': remark,
  };


  factory ProgressLog.fromMap(Map<String, dynamic> m) => ProgressLog(
    id: m['id'] as int?,
    taskId: m['task_id'] as int,
    date: DateTime.parse(m['date'] as String),
    hours: (m['hours'] as num).toDouble(),
    remark: m['remark'] as String?,
  );
}