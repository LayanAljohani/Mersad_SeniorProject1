import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Uses the system photo picker. The selected image is saved only with Save Changes.
abstract final class ProfilePhoto {
  static const _channel = MethodChannel('com.mersad/profile_photo');
  static Future<String?> choose() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      throw StateError('Choose your profile photo in the iPhone app.');
    }
    try {
      return await _channel.invokeMethod<String>('choose');
    } on PlatformException catch (e) {
      throw StateError(e.message ?? 'The photo could not be selected.');
    }
  }
}
