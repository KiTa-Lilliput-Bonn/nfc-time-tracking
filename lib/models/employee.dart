import 'package:equatable/equatable.dart';
import 'package:nfc_time_tracking/utils/semicolon_csv.dart';

class Employee extends Equatable {
  const Employee({
    required this.id,
    required this.name,
    required this.nfcTagId,
  });

  final String id;
  final String name;
  final String nfcTagId;

  String toCsvRow() => encodeSemicolonRow([id, name, nfcTagId]);

  factory Employee.fromCsvRow(String row) {
    final parts = decodeSemicolonRow(row);
    if (parts.length != 3) {
      throw FormatException('Invalid employee csv row: $row');
    }
    return Employee(
      id: parts[0].trim(),
      name: parts[1].trim(),
      nfcTagId: parts[2].trim(),
    );
  }

  @override
  List<Object?> get props => [id, name, nfcTagId];
}
