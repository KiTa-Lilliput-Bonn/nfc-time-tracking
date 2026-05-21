import 'package:csv/csv.dart';

/// RFC4180-ähnliche Semikolon-CSV-Zeilen (eine Zeile = ein Datensatz).
/// Zeilenumbrüche in Feldinhalten werden beim Schreiben durch Leerzeichen ersetzt,
/// damit [File.readAsLines] weiterhin ein Eintrag pro Zeile liefert.

final Csv _semicolonCsv = Csv(
  fieldDelimiter: ';',
  lineDelimiter: '',
  autoDetect: false,
);

String sanitizeCsvLineBreaks(String value) {
  return value.replaceAll(RegExp(r'[\r\n]+'), ' ');
}

/// Encodiert eine Datenzeile ohne abschließenden Zeilenumbruch.
String encodeSemicolonRow(List<String> fields) {
  final sanitized = fields.map(sanitizeCsvLineBreaks).toList();
  return _semicolonCsv.encode([sanitized]);
}

/// Decodiert eine einzelne CSV-Zeile zu Feldern.
List<String> decodeSemicolonRow(String line) {
  final trimmed = line.trimRight();
  if (trimmed.isEmpty) {
    return [];
  }
  final rows = _semicolonCsv.decode(trimmed);
  if (rows.isEmpty) {
    return [];
  }
  return rows.first.map((cell) => cell?.toString() ?? '').toList();
}
