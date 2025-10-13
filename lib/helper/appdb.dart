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
  }

  // Policy helpers
  Future<Map<String, dynamic>> getPolicy() async {
    final rows = await (await db).query('policy', where: 'id = 1');
    if (rows.isEmpty) return {'daily_hours': 0.0, 'weekly_hours': 0.0, 'monthly_tasks': 0};
    return rows.first;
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
