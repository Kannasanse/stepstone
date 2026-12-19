class CsvCodec {
  const CsvCodec._();

  static List<List<String>> decode(String input) {
    final source = input.startsWith('\uFEFF') ? input.substring(1) : input;
    final rows = <List<String>>[];
    final row = <String>[];
    final field = StringBuffer();
    var quoted = false;

    for (var index = 0; index < source.length; index++) {
      final character = source[index];
      if (quoted) {
        if (character == '"') {
          if (index + 1 < source.length && source[index + 1] == '"') {
            field.write('"');
            index++;
          } else {
            quoted = false;
          }
        } else {
          field.write(character);
        }
        continue;
      }

      if (character == '"' && field.length == 0) {
        quoted = true;
      } else if (character == ',' || character == '\n' || character == '\r') {
        row.add(field.toString());
        field.clear();
        if (character == ',') continue;
        if (character == '\r' &&
            index + 1 < source.length &&
            source[index + 1] == '\n') {
          index++;
        }
        rows.add(List.unmodifiable(row));
        row.clear();
      } else if (character == '"') {
        throw const FormatException('The CSV contains an unexpected quote.');
      } else {
        field.write(character);
      }
    }

    if (quoted) {
      throw const FormatException('The CSV contains an unclosed quoted field.');
    }
    if (field.length > 0 || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(List.unmodifiable(row));
    }
    return rows;
  }

  static String encode(List<List<Object?>> rows) {
    return rows.map((row) => row.map(_encodeField).join(',')).join('\r\n');
  }

  static String _encodeField(Object? value) {
    final text = value?.toString() ?? '';
    if (!text.contains(RegExp('[",\\r\\n]'))) return text;
    return '"${text.replaceAll('"', '""')}"';
  }
}
