import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:in_app_update/in_app_update.dart';

import '../translations/locale_keys.dart';

/// Asks Google Play whether a newer release exists and starts the update.
abstract interface class UpdateChecker {
  Future<bool> isUpdateAvailable();

  /// Play's own update screen. Returns false if it could not run.
  Future<bool> startUpdate();
}

class PlayUpdateChecker implements UpdateChecker {
  const PlayUpdateChecker();

  @override
  Future<bool> isUpdateAvailable() async {
    // Only Play installs on Android can answer; anything else is "no".
    if (kIsWeb || !Platform.isAndroid) return false;
    final AppUpdateInfo info = await InAppUpdate.checkForUpdate();
    return info.updateAvailability == UpdateAvailability.updateAvailable &&
        info.immediateUpdateAllowed;
  }

  @override
  Future<bool> startUpdate() async {
    final AppUpdateResult r = await InAppUpdate.performImmediateUpdate();
    return r == AppUpdateResult.success;
  }
}

/// Shows "Update available" once per app launch when Play has a newer
/// release. "Later" dismisses it until the next launch.
class UpdateService extends GetxService {
  UpdateService([this._checker = const PlayUpdateChecker()]);

  final UpdateChecker _checker;
  bool _promptedThisLaunch = false;

  Future<void> promptIfAvailable() async {
    if (_promptedThisLaunch) return;
    _promptedThisLaunch = true;
    try {
      if (!await _checker.isUpdateAvailable()) return;
      final bool? update = await Get.dialog<bool>(
        AlertDialog(
          title: Text(LocaleKeys.updateTitle.tr),
          content: Text(LocaleKeys.updateMessage.tr),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text(LocaleKeys.updateLater.tr),
            ),
            FilledButton(
              onPressed: () => Get.back(result: true),
              child: Text(LocaleKeys.updateNow.tr),
            ),
          ],
        ),
      );
      if (update ?? false) await _checker.startUpdate();
    } catch (error) {
      // Not a Play install, offline, or Play unavailable: just skip.
      debugPrint('Update check failed: $error');
    }
  }
}
