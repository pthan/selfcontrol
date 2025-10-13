class Policy {
  final double dailyHours;
  final double weeklyHours;
  final int monthlyTasks;
  Policy({required this.dailyHours, required this.weeklyHours, required this.monthlyTasks});

  factory Policy.fromMap(Map<String, dynamic> m) => Policy(
        dailyHours: (m['daily_hours'] as num?)?.toDouble() ?? 0.0,
        weeklyHours: (m['weekly_hours'] as num?)?.toDouble() ?? 0.0,
        monthlyTasks: (m['monthly_tasks'] as num?)?.toInt() ?? 0,
      );
}

