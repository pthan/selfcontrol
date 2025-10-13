import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helper/appdb.dart';
import '../model/goal.dart';
import '../model/progresslog.dart';
import '../model/task.dart';
import '../model/todoitem.dart';
final dbProvider = Provider<AppDb>((_) => AppDb.instance);


final goalsProvider = FutureProvider<List<Goal>>((ref) async {
  final rows = await ref.read(dbProvider).query('goals', orderBy: 'end_date ASC');
  return rows.map(Goal.fromMap).toList();
});


final tasksByGoalProvider = FutureProvider.family<List<Task>, int>((ref, goalId) async {
  final rows = await ref.read(dbProvider).query('tasks', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'id DESC');
  return rows.map(Task.fromMap).toList();
});


final logsByTaskProvider = FutureProvider.family<List<ProgressLog>, int>((ref, taskId) async {
  final rows = await ref.read(dbProvider).query('progress_logs', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'date DESC');
  return rows.map(ProgressLog.fromMap).toList();
});


final todosTodayProvider = FutureProvider<List<TodoItem>>((ref) async {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day);
  final end = start.add(const Duration(days: 1));
  final rows = await (await ref.read(dbProvider).db).rawQuery(
    'SELECT * FROM todos WHERE due_at >= ? AND due_at < ? ORDER BY due_at ASC',
    [start.toIso8601String(), end.toIso8601String()],
  );
  return rows.map(TodoItem.fromMap).toList();
});
