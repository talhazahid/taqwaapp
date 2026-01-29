String buildHadithShareText({
  required String text,
  String? arabic,
  String? narrator,
  String? reference,
}) {
  final buffer = StringBuffer();
  if (arabic != null && arabic.trim().isNotEmpty) {
    buffer.writeln(arabic.trim());
    buffer.writeln();
  }
  if (narrator != null && narrator.trim().isNotEmpty) {
    buffer.writeln(narrator.trim());
  }
  buffer.writeln(text.trim());
  if (reference != null && reference.trim().isNotEmpty) {
    buffer.writeln();
    buffer.writeln(reference.trim());
  }
  return buffer.toString().trim();
}
