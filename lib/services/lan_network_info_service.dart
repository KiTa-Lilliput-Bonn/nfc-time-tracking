import 'dart:io';

class LanNetworkInfoService {
  /// Ermittelt die beste lokale LAN-Adresse (RFC 1918), z. B. für „Erreichbar unter“.
  ///
  /// Öffentliche IPs und Adressen von Mobilfunk-/VPN-/Sonst-Schnittstellen werden
  /// ausgeblendet; es wird höchstens eine IPv4 zurückgegeben.
  Future<List<InternetAddress>> getLanAddresses() async {
    final interfaces = await NetworkInterface.list(
      includeLinkLocal: false,
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );

    final candidates = <({InternetAddress addr, String ifaceName})>[];
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (addr.type != InternetAddressType.IPv4) continue;
        if (addr.isLoopback) continue;
        if (!_isPrivateLanIPv4(addr)) continue;
        candidates.add((addr: addr, ifaceName: iface.name));
      }
    }

    if (candidates.isEmpty) return const [];

    candidates.sort((a, b) {
      final diff = _lanPriorityScore(b) - _lanPriorityScore(a);
      if (diff != 0) return diff;
      return a.addr.address.compareTo(b.addr.address);
    });

    return [candidates.first.addr];
  }

  static bool _isPrivateLanIPv4(InternetAddress addr) {
    final b = addr.rawAddress;
    if (b.length != 4) return false;
    final first = b[0];
    final second = b[1];
    if (first == 10) return true;
    if (first == 172 && second >= 16 && second <= 31) return true;
    if (first == 192 && second == 168) return true;
    return false;
  }

  static int _lanPriorityScore(({InternetAddress addr, String ifaceName}) c) {
    return _addressClassScore(c.addr) + _interfaceBonus(c.ifaceName);
  }

  /// Typisches Heim-WLAN (192.168.x) vor Firmen-/VPN-Bereichen.
  static int _addressClassScore(InternetAddress addr) {
    final b = addr.rawAddress;
    final first = b[0];
    final second = b[1];
    if (first == 192 && second == 168) return 300;
    if (first == 172 && second >= 16 && second <= 31) return 200;
    if (first == 10) return 100;
    return 0;
  }

  static int _interfaceBonus(String name) {
    final n = name.toLowerCase();
    if (n.contains('wlan')) return 50;
    if (n.contains('wifi')) return 50;
    if (n == 'en0') return 40;
    if (n.contains('eth')) return 30;
    return 0;
  }
}
