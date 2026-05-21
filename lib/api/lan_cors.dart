import 'package:shelf/shelf.dart';

/// CORS für Browser-Zugriff auf die LAN-API (z. B. Superadmin „API testen“ vom Desktop).
///
/// Echo von `Origin`, falls gesetzt (kompatibel mit `Authorization`), sonst `*`.
/// Behandelt `OPTIONS` (Preflight) ohne nachfolgende Handler.
Middleware lanApiCors() {
  return (Handler inner) {
    return (Request request) async {
      final corsHeaders = _lanCorsHeaders(request);

      if (request.method == 'OPTIONS') {
        return Response(204, headers: corsHeaders);
      }

      final response = await inner(request);
      return response.change(headers: corsHeaders);
    };
  };
}

Map<String, Object> _lanCorsHeaders(Request request) {
  final origin = request.headers['origin'] ?? request.headers['Origin'];
  final allowOrigin =
      (origin != null && origin.isNotEmpty) ? origin : '*';
  return <String, Object>{
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type, Accept',
    'Access-Control-Max-Age': '86400',
  };
}
