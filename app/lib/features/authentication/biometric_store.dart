import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The credential is protected by the enrolled biometric set in iOS Keychain.
/// It is never written to preferences, logs, or a project artifact.
abstract final class BiometricStore {
  static const _channel = MethodChannel('com.mersad/biometric');
  static bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static Future<bool> supported() async {
    if (!_ios) return false;
    try { return await _channel.invokeMethod<bool>('supported') ?? false; }
    on PlatformException { return false; }
    on MissingPluginException { return false; }
  }
  static Future<String?> readCredential() async {
    if (!_ios) return null;
    try { return await _channel.invokeMethod<String>('read'); }
    on MissingPluginException { return null; }
    on PlatformException catch (e) {
      throw StateError(e.message ?? 'Biometric sign-in could not be completed.');
    }
  }
  static Future<bool> saveCredential(String credential) async {
    if (!_ios) return false;
    try { return await _channel.invokeMethod<bool>('save', {'credential':credential}) ?? false; }
    on PlatformException { return false; }
    on MissingPluginException { return false; }
  }
}
