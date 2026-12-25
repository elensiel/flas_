class FontEntry {
  const FontEntry({required this.id, required this.label, this.family});

  final String id;
  final String label;
  final String? family;
}

class AppFonts {
  const AppFonts._();

  static const all = [
    FontEntry(id: 'fredoka', label: 'fredoka', family: 'Fredoka'),
    FontEntry(id: 'system', label: 'System'),
  ];

  static FontEntry byId(String id) =>
      all.firstWhere((f) => f.id == id, orElse: () => all[0]);
}
