import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';

class TodoTaskScreen extends StatefulWidget {
  const TodoTaskScreen({super.key});

  @override
  State<TodoTaskScreen> createState() => _TodoTaskScreenState();
}

class _TodoTaskScreenState extends State<TodoTaskScreen> {
  Future<List<Map<String, Object?>>> _loadLoopTasks() async {
    final db = await AppDb.instance.db;
    return await db.rawQuery('''
SELECT lt.*, t.title AS task_title, g.title AS goal_title
  FROM loop_task lt
  LEFT JOIN tasks t ON lt.task_id = t.id
  LEFT JOIN goals g ON t.goal_id = g.id
 ORDER BY CASE WHEN lt.status = 'running' THEN 0 ELSE 1 END,
          lt.is_forever DESC,
          COALESCE(lt.expire_at, '') ASC,
          lt.start_time DESC
''');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('EveryDay Task'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _loadLoopTasks(),
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = s.data ?? const <Map<String, Object?>>[];
          if (items.isEmpty) return const Center(child: Text('No EveryDay tasks yet.'));
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 0),
            itemBuilder: (_, i) {
              final r = items[i];
              final title = (r['title'] as String?) ?? '';
              final isForever = ((r['is_forever'] as int?) ?? 0) == 1;
              final expireAtStr = r['expire_at'] as String?;
              final startStr = r['start_time'] as String?;
              final endStr = r['end_time'] as String?;
              final totalHr = (r['total_working_hr'] as num?)?.toDouble();
              final goalName = (r['goal'] as String?) ?? (r['goal_title'] as String?);
              final taskName = (r['task'] as String?) ?? (r['task_title'] as String?);
              final status = (r['status'] as String?) ?? 'running';
              final isRunning = status == 'running';
              final fmt = DateFormat.yMMMd().add_Hm();
              final sub = <String>[];
              if (startStr != null) {
                try { sub.add('Start: ' + fmt.format(DateTime.parse(startStr))); } catch (_) {}
              }
              if (endStr != null) {
                try { sub.add('End: ' + fmt.format(DateTime.parse(endStr))); } catch (_) {}
              }
              if (totalHr != null) sub.add('Planned: ' + totalHr.toStringAsFixed(2) + ' hr');
              if (goalName != null) sub.add('Goal: ' + goalName);
              if (taskName != null) sub.add('Task: ' + taskName);
              sub.add(isForever
                  ? 'Repeats: Forever'
                  : (expireAtStr != null ? 'Repeats until: ' + DateFormat.yMMMd().format(DateTime.parse(expireAtStr)) : 'Repeats until: -'));

              final leadingIcon = isRunning
                  ? const Icon(Icons.check_circle, color: Colors.green)
                  : const Icon(Icons.cancel, color: Colors.red);
              final titleStyle = isRunning
                  ? null
                  : TextStyle(decoration: TextDecoration.lineThrough, color: Theme.of(context).disabledColor);

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ListTile(
                  leading: leadingIcon,
                  title: Text(title.isEmpty ? 'EveryDay Task' : title, style: titleStyle),
                  subtitle: Text(sub.join('  •  ')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isRunning)
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              final id = (r['id'] as int?) ?? (r['id'] as num?)?.toInt();
                              if (id != null) {
                                final now = DateTime.now().toIso8601String();
                                await (await AppDb.instance.db).update(
                                  'loop_task',
                                  {'is_forever': 0, 'expire_at': now, 'status': 'finished'},
                                  where: 'id = ?',
                                  whereArgs: [id],
                                );
                              }
                            } catch (_) {}
                            if (mounted) setState(() {});
                          },
                          icon: const Icon(Icons.stop_circle, color: Colors.red),
                          label: const Text('End'),
                        )
                      else
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              final id = (r['id'] as int?) ?? (r['id'] as num?)?.toInt();
                              if (id != null) {
                                await (await AppDb.instance.db).update(
                                  'loop_task',
                                  {'status': 'running'},
                                  where: 'id = ?',
                                  whereArgs: [id],
                                );
                              }
                            } catch (_) {}
                            if (mounted) setState(() {});
                          },
                          icon: const Icon(Icons.play_circle, color: Colors.green),
                          label: const Text('Start'),
                        ),
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit),
                        onPressed: () => _openEditLoopTask(r),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

extension on _TodoTaskScreenState {
  Future<void> _openEditLoopTask(Map<String, Object?> row) async {
    final db = await AppDb.instance.db;
    final int? id = (row['id'] as int?) ?? (row['id'] as num?)?.toInt();
    if (id == null) return;
    String title = (row['title'] as String?) ?? '';
    bool isForever = ((row['is_forever'] as int?) ?? 0) == 1;
    DateTime? expireAt = (row['expire_at'] as String?) != null && (row['expire_at'] as String).isNotEmpty
        ? DateTime.tryParse(row['expire_at'] as String)
        : null;
    DateTime? startTime = (row['start_time'] as String?) != null ? DateTime.tryParse(row['start_time'] as String) : null;
    DateTime? endTime = (row['end_time'] as String?) != null ? DateTime.tryParse(row['end_time'] as String) : null;

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Edit EveryDay Task'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: TextEditingController(text: title),
                    onChanged: (v) => title = v,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Forever'),
                    value: isForever,
                    onChanged: (v) => setStateDialog(() => isForever = v),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: Text('Expire: ' + (expireAt == null ? '-' : DateFormat.yMMMd().add_Hm().format(expireAt!)))),
                      TextButton(
                        onPressed: isForever
                            ? null
                            : () async {
                                final d = await showDatePicker(
                                  context: context,
                                  firstDate: DateTime.now().subtract(const Duration(days: 3650)),
                                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                                  initialDate: expireAt ?? DateTime.now(),
                                );
                                if (d == null) return;
                                final t = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay.fromDateTime(expireAt ?? DateTime.now()),
                                  initialEntryMode: TimePickerEntryMode.dial,
                                  builder: (ctx2, child) {
                                    final mq = MediaQuery.of(ctx2);
                                    return MediaQuery(
                                      data: mq.copyWith(alwaysUse24HourFormat: false),
                                      child: child ?? const SizedBox.shrink(),
                                    );
                                  },
                                );
                                if (t == null) return;
                                setStateDialog(() => expireAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                              },
                        child: const Text('Pick'),
                      ),
                    ],
                  ),
                  const Divider(),
                  Row(
                    children: [
                      Expanded(child: Text('Start: ' + (startTime == null ? '-' : DateFormat.Hm().format(startTime!)))),
                      TextButton(
                        onPressed: () async {
                          final base = startTime ?? DateTime.now();
                          final tod = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(base),
                            initialEntryMode: TimePickerEntryMode.dial,
                            builder: (ctx2, child) {
                              final mq = MediaQuery.of(ctx2);
                              return MediaQuery(
                                data: mq.copyWith(alwaysUse24HourFormat: false),
                                child: child ?? const SizedBox.shrink(),
                              );
                            },
                          );
                          if (tod != null) {
                            final today = DateTime.now();
                            setStateDialog(() => startTime = DateTime(today.year, today.month, today.day, tod.hour, tod.minute));
                          }
                        },
                        child: const Text('Pick Start'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: Text('End: ' + (endTime == null ? '-' : DateFormat.Hm().format(endTime!)))),
                      TextButton(
                        onPressed: () async {
                          final base = endTime ?? (startTime ?? DateTime.now()).add(const Duration(hours: 1));
                          final tod = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(base),
                            initialEntryMode: TimePickerEntryMode.dial,
                            builder: (ctx2, child) {
                              final mq = MediaQuery.of(ctx2);
                              return MediaQuery(
                                data: mq.copyWith(alwaysUse24HourFormat: false),
                                child: child ?? const SizedBox.shrink(),
                              );
                            },
                          );
                          if (tod != null) {
                            final today = DateTime.now();
                            setStateDialog(() => endTime = DateTime(today.year, today.month, today.day, tod.hour, tod.minute));
                          }
                        },
                        child: const Text('Pick End'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await db.update(
                    'loop_task',
                    {
                      'title': title,
                      'is_forever': isForever ? 1 : 0,
                      'expire_at': isForever ? null : expireAt?.toIso8601String(),
                      'start_time': startTime?.toIso8601String(),
                      'end_time': endTime?.toIso8601String(),
                    },
                    where: 'id = ?',
                    whereArgs: [id],
                  );
                  if (mounted) setState(() {});
                  if (context.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Save failed: $e')),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
