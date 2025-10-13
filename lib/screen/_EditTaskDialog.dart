import 'package:flutter/material.dart';

import '../helper/appdb.dart';
import '../model/task.dart';

class EditTaskDialog extends StatefulWidget {
  final Task task;
  const EditTaskDialog({super.key, required this.task});

  @override
  State<EditTaskDialog> createState() => _EditTaskDialogState();
}

class _EditTaskDialogState extends State<EditTaskDialog> {
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _planned;
  late bool _isDone;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task.title);
    _desc = TextEditingController(text: widget.task.note ?? '');
    _planned = TextEditingController(
        text: widget.task.plannedHours != null
            ? widget.task.plannedHours!.toString()
            : '');
    _isDone = widget.task.isDone;
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _planned.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Task'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _desc,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLines: 2,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _planned,
              decoration:
                  const InputDecoration(labelText: 'Planned hours (e.g., 5.0)'),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mark as done'),
              value: _isDone,
              onChanged: (v) => setState(() => _isDone = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_title.text.trim().isEmpty) return;
            final planned = double.tryParse(_planned.text.trim());
            final updated = Task(
              id: widget.task.id,
              goalId: widget.task.goalId,
              title: _title.text.trim(),
              note: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
              plannedHours: planned,
              isDone: _isDone,
            );
            await AppDb.instance.update('tasks', updated.toMap(), widget.task.id!);
            if (context.mounted) Navigator.pop(context, updated);
          },
          child: const Text('Save'),
        )
      ],
    );
  }
}

