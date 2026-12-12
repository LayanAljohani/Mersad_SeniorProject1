import Flutter
import UIKit
import LocalAuthentication
import Security
import PhotosUI

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var biometricChannel: FlutterMethodChannel?
  private var photoChannel: FlutterMethodChannel?
  private var photoResult: FlutterResult?
  private let biometricService = "com.mersad.rider.biometric"
  private let biometricAccount = "rider-device-credential"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MersadBiometricStore") else { return }
    let channel = FlutterMethodChannel(name: "com.mersad/biometric", binaryMessenger: registrar.messenger())
    biometricChannel = channel
    let photos = FlutterMethodChannel(name: "com.mersad/profile_photo", binaryMessenger: registrar.messenger())
    photoChannel = photos
    photos.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      guard call.method == "choose" else { result(FlutterMethodNotImplemented); return }
      guard self.photoResult == nil else { result(FlutterError(code: "picker_busy", message: "Finish selecting the current photo first.", details: nil)); return }
      guard var presenter = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else {
        result(FlutterError(code: "picker_unavailable", message: "The photo picker is unavailable.", details: nil)); return
      }
      while let presented = presenter.presentedViewController { presenter = presented }
      var config = PHPickerConfiguration()
      config.filter = .images
      config.selectionLimit = 1
      let picker = PHPickerViewController(configuration: config)
      picker.delegate = self
      self.photoResult = result
      presenter.present(picker, animated: true)
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "supported":
        var error: NSError?
        result(LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error))
      case "save":
        guard let args = call.arguments as? [String: Any],
              let credential = args["credential"] as? String,
              credential.count >= 32, credential.count <= 512,
              let data = credential.data(using: .utf8) else { result(false); return }
        self.saveCredential(data, result: result)
      case "read":
        self.readCredential(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func baseQuery() -> [String: Any] {
    return [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: biometricService,
            kSecAttrAccount as String: biometricAccount]
  }

  private func saveCredential(_ data: Data, result: @escaping FlutterResult) {
    let storedQuery = baseQuery()
    DispatchQueue.global(qos: .userInitiated).async {
      var error: NSError?
      let context = LAContext()
      guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
            let access = SecAccessControlCreateWithFlags(nil,
              kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else {
        DispatchQueue.main.async { result(false) }; return
      }
      var query = storedQuery
      SecItemDelete(query as CFDictionary)
      query[kSecValueData as String] = data
      query[kSecAttrAccessControl as String] = access
      query[kSecAttrSynchronizable as String] = false
      let status = SecItemAdd(query as CFDictionary, nil)
      DispatchQueue.main.async { result(status == errSecSuccess) }
    }
  }

  private func readCredential(result: @escaping FlutterResult) {
    let storedQuery = baseQuery()
    DispatchQueue.global(qos: .userInitiated).async {
      let context = LAContext()
      context.localizedFallbackTitle = ""
      var query = storedQuery
      query[kSecReturnData as String] = true
      query[kSecMatchLimit as String] = kSecMatchLimitOne
      query[kSecUseAuthenticationContext as String] = context
      query[kSecUseOperationPrompt as String] = "Sign in to MERSAD"
      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      if status == errSecItemNotFound {
        DispatchQueue.main.async { result(nil) }; return
      }
      if status == errSecSuccess, let data = item as? Data,
         let credential = String(data: data, encoding: .utf8) {
        DispatchQueue.main.async { result(credential) }; return
      }
      let message = status == errSecUserCanceled ? "Biometric sign-in was cancelled." : "Sign in with your rider ID or phone to enable biometric login again."
      DispatchQueue.main.async { result(FlutterError(code: "biometric_unavailable", message: message, details: nil)) }
    }
  }
}


extension AppDelegate: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let reply = photoResult else { return }
    photoResult = nil
    guard let provider = results.first?.itemProvider else { reply(nil); return }
    guard provider.canLoadObject(ofClass: UIImage.self) else {
      reply(FlutterError(code: "image_unavailable", message: "Choose a supported image.", details: nil)); return
    }
    provider.loadObject(ofClass: UIImage.self) { object, error in
      guard let image = object as? UIImage, image.size.width > 0, image.size.height > 0 else {
        DispatchQueue.main.async { reply(FlutterError(code: "image_unavailable", message: "The image could not be loaded.", details: nil)) }; return
      }
      let ratio = min(1, 512 / max(image.size.width, image.size.height))
      let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      let resized = UIGraphicsImageRenderer(size: size, format: format).image { context in
        UIColor.white.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        image.draw(in: CGRect(origin: .zero, size: size))
      }
      guard let data = resized.jpegData(compressionQuality: 0.75), data.count <= 180000 else {
        DispatchQueue.main.async { reply(FlutterError(code: "image_too_large", message: "Choose a smaller photo.", details: nil)) }; return
      }
      DispatchQueue.main.async { reply(data.base64EncodedString()) }
    }
  }
}
