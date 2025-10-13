
class Goal {
  final int? id;
  final String title;
  final String? description;
  final DateTime endDate;
  Goal({this.id, required this.title, this.description, required this.endDate});


  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'description': description,
    'end_date': endDate.toIso8601String(),
  };


  factory Goal.fromMap(Map<String, dynamic> m) => Goal(
    id: m['id'] as int?,
    title: m['title'] as String,
    description: m['description'] as String?,
    endDate: DateTime.parse(m['end_date'] as String),
  );
}