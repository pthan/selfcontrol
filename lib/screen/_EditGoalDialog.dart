import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/goal.dart';

class EditGoalDialog extends StatefulWidget {
  final Goal goal;
  const EditGoalDialog({super.key, required this.goal});

  @override
  State<EditGoalDialog> createState() => _EditGoalDialogState();
}

class _EditGoalDialogState extends State<EditGoalDialog> {
  late final TextEditingController _title;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.goal.title);
    _end = widget.goal.endDate;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Goal'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('End: ${DateFormat.yMMMd().format(_end)}')),
            TextButton(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                  initialDate: _end.isBefore(DateTime(2000)) ? DateTime.now() : _end,
                );
                if (d != null) setState(() => _end = d);
              },
              child: const Text('Pick'),
            ),
          ])
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            final title = _title.text.trim();
            if (title.isEmpty || widget.goal.id == null) return;
            await AppDb.instance.update('goals', {
              'title': title,
              'end_date': _end.toIso8601String(),
              'description': widget.goal.description,
            }, widget.goal.id!);
            // Update loop_task.expire_at for all tasks under this goal
            try {
              final db = await AppDb.instance.db;
              await db.rawUpdate(
                'UPDATE loop_task SET expire_at = ? WHERE task_id IN (SELECT id FROM tasks WHERE goal_id = ?)',
                [_end.toIso8601String(), widget.goal.id!],
              );
            } catch (_) {/* ignore optional sync errors */}
            if (context.mounted) Navigator.pop(context, true);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
