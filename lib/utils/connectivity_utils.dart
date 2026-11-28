import 'dart:io' show FileSystemEntity, FileSystemEntityType, Platform;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:nm/nm.dart';

abstract final class ConnectivityUtils {
  static bool get _hasSystemDbusSocket {
    if (Platform.environment.containsKey('DBUS_SYSTEM_BUS_ADDRESS')) {
      return true;
    }
    return FileSystemEntity.typeSync('/run/dbus/system_bus_socket') !=
            FileSystemEntityType.notFound ||
        FileSystemEntity.typeSync('/var/run/dbus/system_bus_socket') !=
            FileSystemEntityType.notFound;
  }

  static Future<bool> get isWiFi async {
    try {
      if (Platform.isLinux) {
        if (!_hasSystemDbusSocket) {
          return true;
        }
        final client = NetworkManagerClient();
        try {
          await client.connect().timeout(const Duration(seconds: 2));
          return switch (client.metered) {
            NetworkManagerMetered.yes ||
            NetworkManagerMetered.guessYes => false,
            _ => true,
          };
        } finally {
          await client.close().timeout(const Duration(seconds: 1));
        }
      }
      return PlatformUtils.isMobile &&
          (await Connectivity().checkConnectivity()).contains(
            ConnectivityResult.wifi,
          );
    } catch (_) {
      return true;
    }
  }
}
