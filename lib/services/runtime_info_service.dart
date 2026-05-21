import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

class RuntimeInfoService {
  RuntimeInfoService({DeviceInfoPlugin? plugin}) : _plugin = plugin ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _plugin;

  Future<bool> isAndroidEmulator() async {
    if (!Platform.isAndroid) {
      return false;
    }
    final androidInfo = await _plugin.androidInfo;
    return !androidInfo.isPhysicalDevice;
  }
}
