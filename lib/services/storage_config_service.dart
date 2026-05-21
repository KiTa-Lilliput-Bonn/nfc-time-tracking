/// Feste Pfade für CSV-Dateien im internen App-Speicher ([getApplicationDocumentsDirectory]).
class StorageConfigService {
  const StorageConfigService({
    required this.stampsFilePath,
    required this.usersFilePath,
  });

  final String stampsFilePath;
  final String usersFilePath;
}
