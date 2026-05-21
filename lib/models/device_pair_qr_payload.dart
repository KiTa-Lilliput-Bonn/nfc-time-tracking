/// QR payload from central server admin UI: `{"t","c","n","u"}`.
class DevicePairQrPayload {
  const DevicePairQrPayload({
    required this.token,
    required this.clientId,
    required this.label,
    required this.serverBaseUrl,
  });

  final String token;
  final String clientId;
  final String label;
  final String serverBaseUrl;

  /// Parses JSON map from QR scan. Throws [FormatException] on invalid payload.
  static DevicePairQrPayload fromJsonMap(Map<dynamic, dynamic> decoded) {
    final token = decoded['t']?.toString().trim();
    final clientId = decoded['c']?.toString().trim();
    final label = decoded['n']?.toString().trim() ?? '';
    final serverBaseUrl = decoded['u']?.toString().trim();

    if (token == null || token.isEmpty) {
      throw const FormatException('QR: pairing token (t) fehlt.');
    }
    if (clientId == null || clientId.isEmpty) {
      throw const FormatException('QR: client id (c) fehlt.');
    }
    if (serverBaseUrl == null || serverBaseUrl.isEmpty) {
      throw const FormatException('QR: server URL (u) fehlt.');
    }

    validateServerBaseUrl(serverBaseUrl);

    return DevicePairQrPayload(
      token: token,
      clientId: clientId,
      label: label,
      serverBaseUrl: serverBaseUrl,
    );
  }

  static void validateServerBaseUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException('QR: server URL (u) ist ungültig.');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const FormatException('QR: server URL muss http oder https sein.');
    }
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      throw const FormatException(
        'QR: server URL darf nicht localhost sein — Admin-UI über LAN-IP öffnen.',
      );
    }
  }
}
