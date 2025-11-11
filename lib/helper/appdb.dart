import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
class AppDb {
  AppDb._();

  static final AppDb instance = AppDb._();
  Database? _db;


  Future<Database> get db async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, 'self_control.sqlite');
    _db = await openDatabase(path, version: 1, onCreate: _onCreate);
    // Lightweight migration to ensure new columns exist
    await _ensureMigrations(_db!);
    return _db!;
  }


  Future<void> _onCreate(Database db, int v) async {
    await db.execute('''
CREATE TABLE goals(
id INTEGER PRIMARY KEY AUTOINCREMENT,
title TEXT NOT NULL,
description TEXT,
end_date TEXT NOT NULL
);
''');
    await db.execute('''
CREATE TABLE tasks(
id INTEGER PRIMARY KEY AUTOINCREMENT,
goal_id INTEGER NOT NULL,
title TEXT NOT NULL,
note TEXT,
is_done INTEGER NOT NULL DEFAULT 0,
planned_hours REAL,
completed_at TEXT,
FOREIGN KEY(goal_id) REFERENCES goals(id) ON DELETE CASCADE
);
''');
    await db.execute('''
CREATE TABLE progress_logs(
id INTEGER PRIMARY KEY AUTOINCREMENT,
task_id INTEGER NOT NULL,
date TEXT NOT NULL,
hours REAL NOT NULL,
remark TEXT,
FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
);
''');
    await db.execute('''
CREATE TABLE todos(
id INTEGER PRIMARY KEY AUTOINCREMENT,
task_id INTEGER,
title TEXT NOT NULL,
due_at TEXT NOT NULL,
done INTEGER NOT NULL DEFAULT 0,
is_daily INTEGER NOT NULL DEFAULT 0,
notification_id INTEGER,
task_type TEXT NOT NULL DEFAULT 'normal',
planned_minutes INTEGER,
FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE SET NULL
);
''');
    await db.execute('''
CREATE TABLE accounts(
id INTEGER PRIMARY KEY AUTOINCREMENT,
name TEXT NOT NULL,
pin TEXT NOT NULL,
created_at TEXT NOT NULL
);
''');
    await db.execute('''
CREATE TABLE policy(
id INTEGER PRIMARY KEY CHECK(id = 1),
daily_hours REAL NOT NULL DEFAULT 0,
weekly_hours REAL NOT NULL DEFAULT 0,
monthly_tasks INTEGER NOT NULL DEFAULT 0
);
''');
    await db.insert('policy', {'id': 1, 'daily_hours': 0, 'weekly_hours': 0, 'monthly_tasks': 0});

    await db.execute('''
CREATE TABLE achievements(
key TEXT PRIMARY KEY,
shown_at TEXT,
dismissed_until TEXT
);
''');
    await db.execute('''
CREATE TABLE working_hr(
id INTEGER PRIMARY KEY AUTOINCREMENT,
date TEXT NOT NULL,
planned_hours REAL NOT NULL DEFAULT 0,
actual_hours REAL NOT NULL DEFAULT 0
);
''');

    // Loop tasks: recurring helpers for daily or goal-based everyday tasks
    await db.execute('''
CREATE TABLE loop_task(
id INTEGER PRIMARY KEY AUTOINCREMENT,
task_id INTEGER,
title TEXT NOT NULL,
total_working_hr REAL,
goal TEXT,
task TEXT,
start_time TEXT NOT NULL,
end_time TEXT,
expire_at TEXT,
is_forever INTEGER NOT NULL DEFAULT 0,
status TEXT NOT NULL DEFAULT 'running',
start_at TEXT,
FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
);
''');
  }


// CRUD helpers
  Future<int> insert(String table, Map<String, dynamic> data) async =>
      (await db).insert(table, data);

  Future<int> update(String table, Map<String, dynamic> data, int id) async =>
      (await db).update(table, data, where: 'id = ?', whereArgs: [id]);

  Future<int> delete(String table, int id) async =>
      (await db).delete(table, where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, dynamic>>> query(String table,
      {String? where, List<Object?>? whereArgs, String? orderBy}) async =>
      (await db).query(
          table, where: where, whereArgs: whereArgs, orderBy: orderBy);


// Aggregates for dashboard
  Future<double> totalHoursForGoal(int goalId) async {
    final rows = await (await db).rawQuery('''
SELECT SUM(hours) as h FROM progress_logs pl
JOIN tasks t ON pl.task_id = t.id
WHERE t.goal_id = ?
''', [goalId]);
    final h = rows.first['h'] as num?;
    return (h ?? 0).toDouble();
  }

  Future<void> _ensureMigrations(Database db) async {
    // Add tasks.is_done if missing
    final cols = await db.rawQuery('PRAGMA table_info(tasks)');
    final hasIsDone = cols.any((c) => (c['name'] as String?) == 'is_done');
    if (!hasIsDone) {
      await db.execute('ALTER TABLE tasks ADD COLUMN is_done INTEGER NOT NULL DEFAULT 0');
    }
    final hasPlanned = cols.any((c) => (c['name'] as String?) == 'planned_hours');
    if (!hasPlanned) {
      await db.execute('ALTER TABLE tasks ADD COLUMN planned_hours REAL');
    }
    final hasCompletedAt = cols.any((c) => (c['name'] as String?) == 'completed_at');
    if (!hasCompletedAt) {
      await db.execute('ALTER TABLE tasks ADD COLUMN completed_at TEXT');
    }
    // Ensure accounts table exists
    final accInfo = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='accounts'");
    if (accInfo.isEmpty) {
      await db.execute('''
CREATE TABLE accounts(
id INTEGER PRIMARY KEY AUTOINCREMENT,
name TEXT NOT NULL,
pin TEXT NOT NULL,
created_at TEXT NOT NULL
);
''');
    }
    // Ensure policy table exists with a single row id=1
    final polInfo = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='policy'");
    if (polInfo.isEmpty) {
      await db.execute('''
CREATE TABLE policy(
id INTEGER PRIMARY KEY CHECK(id = 1),
daily_hours REAL NOT NULL DEFAULT 0,
weekly_hours REAL NOT NULL DEFAULT 0,
monthly_tasks INTEGER NOT NULL DEFAULT 0
);
''');
      await db.insert('policy', {'id': 1, 'daily_hours': 0, 'weekly_hours': 0, 'monthly_tasks': 0});
    }
    // Ensure achievements table exists
    final achInfo = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='achievements'");
    if (achInfo.isEmpty) {
      await db.execute('''
CREATE TABLE achievements(
key TEXT PRIMARY KEY,
shown_at TEXT,
dismissed_until TEXT
);
''');
    }
    // Ensure todos.is_daily exists
    final todosCols = await db.rawQuery('PRAGMA table_info(todos)');
    final hasIsDaily = todosCols.any((c) => (c['name'] as String?) == 'is_daily');
    if (!hasIsDaily) {
      await db.execute('ALTER TABLE todos ADD COLUMN is_daily INTEGER NOT NULL DEFAULT 0');
    }
    // Add todos.planned_minutes for per-todo planned duration
    final hasPlannedMinutes = todosCols.any((c) => (c['name'] as String?) == 'planned_minutes');
    if (!hasPlannedMinutes) {
      await db.execute('ALTER TABLE todos ADD COLUMN planned_minutes INTEGER');
    }
    // Add todos.task_type to distinguish loop-generated vs normal
    final hasTaskType = todosCols.any((c) => (c['name'] as String?) == 'task_type');
    if (!hasTaskType) {
      await db.execute("ALTER TABLE todos ADD COLUMN task_type TEXT NOT NULL DEFAULT 'normal'");
    }
    // Ensure working_hr table exists
    final whInfo = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='working_hr'");
    if (whInfo.isEmpty) {
      await db.execute('''
CREATE TABLE working_hr(
id INTEGER PRIMARY KEY AUTOINCREMENT,
date TEXT NOT NULL,
planned_hours REAL NOT NULL DEFAULT 0,
actual_hours REAL NOT NULL DEFAULT 0
);
''');
      await db.execute("CREATE UNIQUE INDEX IF NOT EXISTS ux_working_hr_date ON working_hr(date)");
    }
    // Consolidate duplicates by day if any (pre-index data)
    final dupDays = await db.rawQuery('''
SELECT substr(date,1,10) as d, COUNT(*) as c
FROM working_hr
GROUP BY substr(date,1,10)
HAVING c > 1
''');
    for (final r in dupDays) {
      final d = r['d'] as String;
      final rows = await db.rawQuery('SELECT id, date, planned_hours, actual_hours FROM working_hr WHERE substr(date,1,10) = ? ORDER BY id ASC', [d]);
      double ph = 0.0, ah = 0.0;
      for (final rr in rows) {
        ph += ((rr['planned_hours'] as num?)?.toDouble() ?? 0.0);
        ah += ((rr['actual_hours'] as num?)?.toDouble() ?? 0.0);
      }
      final keep = rows.first['id'] as int;
      final parts = d.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final day = int.parse(parts[2]);
      final dayStart = DateTime(year, month, day).toIso8601String();
      await db.update('working_hr', {'date': dayStart, 'planned_hours': ph, 'actual_hours': ah}, where: 'id = ?', whereArgs: [keep]);
      // delete the rest
      final idsToDelete = rows.skip(1).map((e) => e['id'] as int).toList();
      for (final id in idsToDelete) {
        await db.delete('working_hr', where: 'id = ?', whereArgs: [id]);
      }
    }
    // Ensure unique index afterwards
    await db.execute("CREATE UNIQUE INDEX IF NOT EXISTS ux_working_hr_date ON working_hr(date)");

    // Ensure loop_task table exists
    final ltInfo = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='loop_task'");
    if (ltInfo.isEmpty) {
      await db.execute('''
CREATE TABLE loop_task(
id INTEGER PRIMARY KEY AUTOINCREMENT,
task_id INTEGER,
title TEXT NOT NULL,
total_working_hr REAL,
goal TEXT,
task TEXT,
start_time TEXT NOT NULL,
end_time TEXT,
expire_at TEXT,
is_forever INTEGER NOT NULL DEFAULT 0,
status TEXT NOT NULL DEFAULT 'running',
start_at TEXT,
FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
);
''');
    }
    // Ensure loop_task.status and loop_task.start_at columns exist
    final ltCols = await db.rawQuery('PRAGMA table_info(loop_task)');
    final hasStatus = ltCols.any((c) => (c['name'] as String?) == 'status');
    if (!hasStatus) {
      await db.execute("ALTER TABLE loop_task ADD COLUMN status TEXT NOT NULL DEFAULT 'running'");
    }
    final hasStartAt = ltCols.any((c) => (c['name'] as String?) == 'start_at');
    if (!hasStartAt) {
      await db.execute('ALTER TABLE loop_task ADD COLUMN start_at TEXT');
    }
  }

  // Ensure today's to-dos exist for all running loop tasks.
  // Picks tasks with (is_forever = 1 OR expire_at >= today) AND (start_at IS NULL OR start_at <= today)
  // Schedules at today's date using the time-of-day from start_time.
  // planned_minutes is derived from total_working_hr when present.
  Future<void> ensureLoopTodosForToday() async {
    final dbi = await db;
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final rows = await dbi.rawQuery('''
SELECT * FROM loop_task
WHERE status = 'running'
  AND (
       is_forever = 1
       OR (expire_at IS NOT NULL AND expire_at >= ?)
  )
  AND (start_at IS NULL OR start_at <= ?)
''', [dayStart.toIso8601String(), dayStart.toIso8601String()]);

    for (final r in rows) {
      try {
        final String title = (r['title'] as String?) ?? 'EveryDay Task';
        final String? startTimeStr = r['start_time'] as String?;
        DateTime dueAt;
        if (startTimeStr != null) {
          final st = DateTime.tryParse(startTimeStr);
          if (st != null) {
            dueAt = DateTime(dayStart.year, dayStart.month, dayStart.day, st.hour, st.minute);
          } else {
            dueAt = dayStart.add(const Duration(hours: 9)); // default 9:00
          }
        } else {
          dueAt = dayStart.add(const Duration(hours: 9));
        }
        // Avoid duplicates for same title on the same day
        final exists = await dbi.query('todos',
            where: 'is_daily = 1 AND title = ? AND due_at >= ? AND due_at < ?',
            whereArgs: [title, dayStart.toIso8601String(), dayEnd.toIso8601String()],
            limit: 1);
        if (exists.isNotEmpty) continue;
        final double? totalHr = (r['total_working_hr'] as num?)?.toDouble();
        final int? plannedMinutes = totalHr != null ? (totalHr * 60).round() : null;
        await dbi.insert('todos', {
          'task_id': null,
          'title': title,
          'due_at': dueAt.toIso8601String(),
          'done': 0,
          'is_daily': 1,
          'notification_id': null,
          'task_type': 'loop',
          'planned_minutes': plannedMinutes,
        });
      } catch (e) {
        debugPrint('ensureLoopTodosForToday insert failed: $e');
      }
    }
    // Update planned/actual aggregates for today
    try {
      await recalcWorkingHoursFor(dayStart);
    } catch (_) {}
  }

  // Policy helpers
  Future<Map<String, dynamic>> getPolicy() async {
    final rows = await (await db).query('policy', where: 'id = 1');
    if (rows.isEmpty) {
      // Defaults when no policy row has been created yet
      return {
        'daily_hours': 7.0,
        'weekly_hours': 7.0 * 7.0, // 49h/week
        'monthly_tasks': 0,
      };
    }
    final row = rows.first;
    double _asDouble(dynamic v) {
      if (v == null) return 0.0;
      if (v is double) return v;
      if (v is int) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0.0;
    }
    final double daily = _asDouble(row['daily_hours']);
    final double weekly = _asDouble(row['weekly_hours']);
    final int monthlyTasks = (row['monthly_tasks'] as int?) ?? 0;
    final double effectiveDaily = daily > 0 ? daily : 7.0;
    final double effectiveWeekly = weekly > 0 ? weekly : (effectiveDaily * 7.0);
    return {
      'daily_hours': effectiveDaily,
      'weekly_hours': effectiveWeekly,
      'monthly_tasks': monthlyTasks,
    };
  }

  Future<void> savePolicy({required double dailyHours, required double weeklyHours, required int monthlyTasks}) async {
    await (await db).update('policy', {
      'daily_hours': dailyHours,
      'weekly_hours': weeklyHours,
      'monthly_tasks': monthlyTasks,
    }, where: 'id = 1');
  }

  Future<double> hoursBetween(DateTime start, DateTime end) async {
    final rows = await (await db).rawQuery(
      'SELECT SUM(hours) as h FROM progress_logs WHERE date >= ? AND date < ?',
      [start.toIso8601String(), end.toIso8601String()],
    );
    final h = rows.first['h'] as num?;
    return (h ?? 0).toDouble();
  }

  Future<int> tasksCompletedBetween(DateTime start, DateTime end) async {
    final rows = await (await db).rawQuery(
      'SELECT COUNT(*) as c FROM tasks WHERE is_done = 1 AND completed_at IS NOT NULL AND completed_at >= ? AND completed_at < ?',
      [start.toIso8601String(), end.toIso8601String()],
    );
    final c = rows.first['c'] as int?;
    return c ?? 0;
  }

  // Achievement helpers
  Future<Map<String, dynamic>?> getAchievement(String key) async {
    final rows = await (await db).query('achievements', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<void> upsertAchievementShown(String key, DateTime shownAt) async {
    final database = await db;
    final exists = await database.query('achievements', where: 'key = ?', whereArgs: [key], limit: 1);
    if (exists.isEmpty) {
      await database.insert('achievements', {'key': key, 'shown_at': shownAt.toIso8601String()});
    } else {
      await database.update('achievements', {'shown_at': shownAt.toIso8601String()}, where: 'key = ?', whereArgs: [key]);
    }
  }

  Future<void> dismissAchievementFor(String key, Duration duration) async {
    final until = DateTime.now().add(duration).toIso8601String();
    final database = await db;
    final exists = await database.query('achievements', where: 'key = ?', whereArgs: [key], limit: 1);
    if (exists.isEmpty) {
      await database.insert('achievements', {'key': key, 'dismissed_until': until});
    } else {
      await database.update('achievements', {'dismissed_until': until}, where: 'key = ?', whereArgs: [key]);
    }
  }

  Future<Map<String, int>> taskCountsForGoal(int goalId) async {
    final database = await db;
    final total = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM tasks WHERE goal_id = ?', [goalId]),
        ) ?? 0;
    final remaining = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM tasks WHERE goal_id = ? AND is_done = 0', [goalId]),
        ) ?? 0;
    final completed = total - remaining;
    return {'total': total, 'remaining': remaining, 'completed': completed};
  }

  Future<double> totalHoursAll() async {
    final rows = await (await db).rawQuery('SELECT SUM(hours) as h FROM progress_logs');
    final h = rows.first['h'] as num?;
    return (h ?? 0).toDouble();
  }

  // Working hours (planned vs actual) helpers
  Future<void> upsertWorkingHours({required DateTime date, required double plannedHours, required double actualHours}) async {
    final dayKey = DateTime(date.year, date.month, date.day).toIso8601String();
    final database = await db;
    final existing = await database.query('working_hr', where: 'date = ?', whereArgs: [dayKey], limit: 1);
    final data = {
      'date': dayKey,
      'planned_hours': plannedHours,
      'actual_hours': actualHours,
    };
    if (existing.isEmpty) {
      await database.insert('working_hr', data);
    } else {
      await database.update('working_hr', data, where: 'id = ?', whereArgs: [existing.first['id']]);
    }
  }

  Future<List<Map<String, Object?>>> workingHoursBetween(DateTime start, DateTime end) async {
    final s = DateTime(start.year, start.month, start.day).toIso8601String();
    final e = DateTime(end.year, end.month, end.day).toIso8601String();
    return await (await db).rawQuery(
      '''
SELECT substr(date,1,10) as d, 
       COALESCE(SUM(planned_hours),0) as planned_hours, 
       COALESCE(SUM(actual_hours),0) as actual_hours
FROM working_hr
WHERE date >= ? AND date < ?
GROUP BY substr(date,1,10)
ORDER BY d ASC
''', [s, e],
    );
  }

  // Recompute and persist working_hr totals for a given calendar day based on todos and logs.
  // planned = sum(planned_minutes) of all todos due that day
  // actual  = sum(hours) from progress_logs on that day
  //           + sum(planned_minutes of todos done that day that have NO progress logs for their task that day)
  Future<void> recalcWorkingHoursFor(DateTime date) async {
    try {
      final dayStart = DateTime(date.year, date.month, date.day);
      final dayEnd = dayStart.add(const Duration(days: 1));
      final dbi = await db;
      // Sum of planned minutes for all todos due that day
      final todoRows = await dbi.rawQuery(
        '''
SELECT 
  COALESCE(SUM(CASE WHEN planned_minutes IS NOT NULL THEN planned_minutes END), 0) as pm
FROM todos
WHERE due_at >= ? AND due_at < ?
''', [dayStart.toIso8601String(), dayEnd.toIso8601String()],
      );
      // Total logged hours on that day
      final logRows = await dbi.rawQuery(
        'SELECT COALESCE(SUM(hours),0) as h FROM progress_logs WHERE date >= ? AND date < ?',
        [dayStart.toIso8601String(), dayEnd.toIso8601String()],
      );
      final pm = (todoRows.first['pm'] as num?)?.toDouble() ?? 0.0;
      final loggedHours = (logRows.first['h'] as num?)?.toDouble() ?? 0.0;

      // Identify tasks that already have logs on that day
      final logTaskRows = await dbi.rawQuery(
        'SELECT DISTINCT task_id FROM progress_logs WHERE date >= ? AND date < ?',
        [dayStart.toIso8601String(), dayEnd.toIso8601String()],
      );
      final Set<int> tasksWithLogs = {
        for (final r in logTaskRows)
          if (r['task_id'] != null) (r['task_id'] as num).toInt(),
      };

      // Sum planned minutes for done todos that have no logs for their task that day
      final doneRows = await dbi.rawQuery(
        '''
SELECT task_id, planned_minutes
  FROM todos
 WHERE due_at >= ? AND due_at < ?
   AND done = 1
   AND planned_minutes IS NOT NULL
''', [dayStart.toIso8601String(), dayEnd.toIso8601String()],
      );
      int extraDoneMinutes = 0;
      for (final r in doneRows) {
        final int? taskId = (r['task_id'] as num?)?.toInt();
        final int pmn = (r['planned_minutes'] as num?)?.toInt() ?? 0;
        // Only include planned minutes if there are no logs for this task that day
        if (taskId == null || !tasksWithLogs.contains(taskId)) {
          extraDoneMinutes += pmn;
        }
      }

      final actualHours = loggedHours + (extraDoneMinutes / 60.0);
      await upsertWorkingHours(
        date: dayStart,
        plannedHours: pm / 60.0,
        actualHours: actualHours,
      );
    } catch (e) {
      // Fail-safe: if anything goes wrong, don’t block the UI or logging
      debugPrint('recalcWorkingHoursFor error: $e');
      try {
        final dayStart = DateTime(date.year, date.month, date.day);
        await upsertWorkingHours(date: dayStart, plannedHours: 0, actualHours: 0);
      } catch (_) {/* ignore */}
    }
  }

  Future<List<Map<String, Object?>>> hoursByGoalBetween(DateTime start, DateTime end) async {
    return await (await db).rawQuery(
      '''
SELECT g.id as goal_id, g.title as goal_title, SUM(pl.hours) as hours
FROM progress_logs pl
JOIN tasks t ON pl.task_id = t.id
JOIN goals g ON t.goal_id = g.id
WHERE pl.date >= ? AND pl.date < ?
GROUP BY g.id, g.title
ORDER BY hours DESC
''', [start.toIso8601String(), end.toIso8601String()],
    );
  }

  Future<List<Map<String, Object?>>> dailyTotals(DateTime start, DateTime end) async {
    return await (await db).rawQuery(
      '''
SELECT substr(pl.date, 1, 10) as d, SUM(pl.hours) as hours
FROM progress_logs pl
WHERE pl.date >= ? AND pl.date < ?
GROUP BY substr(pl.date,1,10)
ORDER BY d ASC
''', [start.toIso8601String(), end.toIso8601String()],
    );
  }

  // Derived working hours series from todos:
  // planned = sum(planned_minutes) per day; actual = sum(planned_minutes where done=1) per day
  Future<List<Map<String, Object?>>> todosPlannedActualByDay(DateTime start, DateTime end) async {
    return await (await db).rawQuery(
      '''
SELECT substr(t.due_at,1,10) as d,
       COALESCE(SUM(CASE WHEN t.planned_minutes IS NOT NULL THEN t.planned_minutes END), 0) / 60.0 as planned_hours,
       COALESCE(SUM(CASE WHEN t.done = 1 AND t.planned_minutes IS NOT NULL THEN t.planned_minutes END), 0) / 60.0 as actual_hours
  FROM todos t
 WHERE t.due_at >= ? AND t.due_at < ?
 GROUP BY substr(t.due_at,1,10)
 ORDER BY d ASC
''', [start.toIso8601String(), end.toIso8601String()],
    );
  }

  // Account helpers
  Future<Map<String, dynamic>?> getAccount() async {
    final rows = await (await db).query('accounts', limit: 1);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<void> saveAccount({required String name, required String pin}) async {
    // Overwrite existing account if present (single-account app)
    final database = await db;
    final existing = await database.query('accounts', limit: 1);
    final data = {
      'name': name,
      'pin': pin,
      'created_at': DateTime.now().toIso8601String(),
    };
    if (existing.isEmpty) {
      await database.insert('accounts', data);
    } else {
      await database.update('accounts', data, where: 'id = ?', whereArgs: [existing.first['id']]);
    }
  }

  Future<bool> verifyPin(String pin) async {
    final acc = await getAccount();
    if (acc == null) return false;
    return (acc['pin'] as String) == pin;
  }
}
