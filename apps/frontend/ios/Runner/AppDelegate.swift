import Flutter
import UIKit
import os

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    MediaEnginePlugin.register(with: engineBridge.pluginRegistry.registrar(forPlugin: "MediaEnginePlugin"))
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceCapabilityPlugin") {
      let channel = FlutterMethodChannel(
        name: "com.workspace180.socialmanager/device_capability",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "getCapabilities" {
          let totalRam = Int64(ProcessInfo.processInfo.physicalMemory)
          let availRam = Int64(os_proc_available_memory())
          let homeUrl = URL(fileURLWithPath: NSHomeDirectory())
          let values = try? homeUrl.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeTotalCapacityKey,
          ])
          let freeDisk = values?.volumeAvailableCapacityForImportantUsage ?? 0
          let totalDisk = Int64(values?.volumeTotalCapacity ?? 0)
          result([
            "platform": "ios",
            "totalRamBytes": totalRam,
            "availRamBytes": availRam,
            "lowMemory": availRam > 0 && availRam < (512 * 1024 * 1024),
            "thresholdBytes": Int64(512 * 1024 * 1024),
            "freeDiskBytes": freeDisk,
            "totalDiskBytes": totalDisk,
            "abis": ["arm64"],
            "deviceModel": UIDevice.current.model,
            "sdkInt": 0,
          ])
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    if let devRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceWakelockChannel") {
      let devChannel = FlutterMethodChannel(
        name: "com.workspace180.socialmanager/device",
        binaryMessenger: devRegistrar.messenger()
      )
      devChannel.setMethodCallHandler { call, result in
        if call.method == "setKeepScreenOn" {
          let args = call.arguments as? [String: Any]
          let enabled = args?["enabled"] as? Bool ?? false
          DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = enabled
            result(true)
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
