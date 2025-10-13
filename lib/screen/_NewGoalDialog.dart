import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/goal.dart';

class NewGoalDialog extends StatefulWidget {
  const NewGoalDialog({super.key});
  @override
  State<NewGoalDialog> createState() => _NewGoalDialogState();
}


class _NewGoalDialogState extends State<NewGoalDialog> {
  final _title = TextEditingController();
  DateTime _end = DateTime.now().add(const Duration(days: 30));
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Goal'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('End: ${DateFormat.yMMMd().format(_end)}')),
            TextButton(onPressed: () async { final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 3650)), initialDate: _end); if (d != null) setState(() => _end = d); }, child: const Text('Pick')),
          ])
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (_title.text.trim().isEmpty) return;
          await AppDb.instance.insert('goals', Goal(title: _title.text.trim(), endDate: _end).toMap());
          if (context.mounted) Navigator.pop(context);
        }, child: const Text('Save')),
      ],
    );
  }
}
