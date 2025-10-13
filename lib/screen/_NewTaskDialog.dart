import 'package:flutter/material.dart';

import '../helper/appdb.dart';
import '../model/task.dart';

class NewTaskDialog extends StatefulWidget {
  final int goalId;
  const NewTaskDialog({super.key, required this.goalId});
  @override
  State<NewTaskDialog> createState() => _NewTaskDialogState();
}

class _NewTaskDialogState extends State<NewTaskDialog> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _planned = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Task'),
      content: SizedBox(
        width: 400,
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
              decoration: const InputDecoration(labelText: 'Planned hours (e.g., 5.0)'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            if (_title.text.trim().isEmpty) return;
            final planned = double.tryParse(_planned.text.trim());
            await AppDb.instance.insert(
              'tasks',
              Task(
                goalId: widget.goalId,
                title: _title.text.trim(),
                note: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
                plannedHours: planned,
              ).toMap(),
            );
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
