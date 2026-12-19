import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Native screen wakelock & external video editor handoff helpers.
abstract final class DeviceMediaHandoffService {
  static const _deviceChannel = MethodChannel('com.workspace180.socialmanager/device');
  static const _launcherChannel = MethodChannel('com.workspace180.socialmanager/app_launcher');

  static const instagramEditsPackage = 'com.instagram.basel';

  /// Keeps the phone screen awake while recording with the Teleprompter Camera.
  static Future<void> setKeepScreenOn(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _deviceChannel.invokeMethod<bool>('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {
      // Safe no-op in widget tests or unsupported platforms
    }
  }

  /// Checks whether Instagram Edits (com.instagram.basel) is installed on Android.
  static Future<bool> isInstagramEditsInstalled() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _launcherChannel.invokeMethod<bool>(
            'isAppInstalled',
            {'package': instagramEditsPackage},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Opens a recorded take or exported Studio video directly in Instagram Edits (when installed)
  /// or falls back gracefully to the native OS share/app chooser.
  static Future<void> openVideoInExternalApp(
    String mediaPath, {
    bool preferInstagramEdits = false,
    String title = 'Open Video In',
  }) async {
    final trimmed = mediaPath.trim();
    if (trimmed.isEmpty) {
      throw StateError('Video file path is empty.');
    }
    if (!kIsWeb && !File(trimmed).existsSync()) {
      throw StateError('Video file no longer exists on this device.');
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (preferInstagramEdits) {
        try {
          await _launcherChannel.invokeMethod<String>('launchExternalVideoEditor', {
            'mediaPath': trimmed,
            'package': instagramEditsPackage,
            'title': title,
          });
          return;
        } on PlatformException {
          // Instagram Edits not installed or rejected targeted intent -> open native chooser below
        }
      }
      try {
        await _launcherChannel.invokeMethod<String>('launchExternalVideoEditor', {
          'mediaPath': trimmed,
          'title': title,
        });
        return;
      } catch (_) {}
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(trimmed, mimeType: 'video/mp4')],
        subject: title,
      ),
    );
  }
}
