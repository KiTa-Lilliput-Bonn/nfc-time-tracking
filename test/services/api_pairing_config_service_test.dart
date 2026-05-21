import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ApiPairingConfigService newPairingService(SharedPreferences prefs) {
    return ApiPairingConfigService(
      preferences: prefs,
      secureStore: InMemorySecureStringStore(),
    );
  }

  test('addClient stores Argon2id PHC and authorizes', () async {
    final prefs = await SharedPreferences.getInstance();
    final svc = newPairingService(prefs);

    final client = await svc.addClient(secret: 'super-secret', label: 'pc');
    expect(client.secretHashPhc, startsWith(r'$argon2id$'));
    expect(client.secretHashPhc, isNot(contains('super-secret')));

    expect(await svc.isAuthorizedBearer('super-secret'), isTrue);
    expect(await svc.isAuthorizedBearer('wrong'), isFalse);
  });

  test('revokeClient disables authorization', () async {
    final prefs = await SharedPreferences.getInstance();
    final svc = newPairingService(prefs);

    final client = await svc.addClient(secret: 's', label: 'x');
    expect(await svc.isAuthorizedBearer('s'), isTrue);

    await svc.revokeClient(client.id);
    expect(await svc.isAuthorizedBearer('s'), isFalse);
  });

  test('upsertClient replaces secret for same server id', () async {
    final prefs = await SharedPreferences.getInstance();
    final svc = newPairingService(prefs);
    const serverId = '0123456789abcdef0123456789abcdef';

    await svc.upsertClient(id: serverId, secret: 'first-secret', label: 'v1');
    expect(await svc.isAuthorizedBearer('first-secret'), isTrue);
    expect(await svc.isAuthorizedBearer('second-secret'), isFalse);

    await svc.upsertClient(id: serverId, secret: 'second-secret', label: 'v2');
    expect((await svc.listClients()).length, 1);
    expect(await svc.isAuthorizedBearer('first-secret'), isFalse);
    expect(await svc.isAuthorizedBearer('second-secret'), isTrue);

    final client = (await svc.listClients()).single;
    expect(client.id, serverId);
    expect(client.label, 'v2');
  });

  test('deleteClient removes client and disables authorization', () async {
    final prefs = await SharedPreferences.getInstance();
    final svc = newPairingService(prefs);

    final client = await svc.addClient(secret: 'del-me', label: 'y');
    expect((await svc.listClients()).length, 1);
    expect(await svc.isAuthorizedBearer('del-me'), isTrue);

    await svc.deleteClient(client.id);
    expect(await svc.listClients(), isEmpty);
    expect(await svc.isAuthorizedBearer('del-me'), isFalse);
  });

  test('migrates legacy SharedPreferences v2 JSON into secure store', () async {
    SharedPreferences.setMockInitialValues({
      'lan_api_clients_v2': '[]',
    });
    final prefs = await SharedPreferences.getInstance();
    final secure = InMemorySecureStringStore();
    final svc = ApiPairingConfigService(preferences: prefs, secureStore: secure);

    expect(prefs.getString('lan_api_clients_v2'), isNotNull);

    await svc.listClients();

    expect(prefs.getString('lan_api_clients_v2'), isNull);
    expect(await secure.read('lan_api_clients_v2'), '[]');
  });
}
