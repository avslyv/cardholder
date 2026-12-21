import AVFoundation
import Flutter
import UIKit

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
    let messenger = engineBridge.applicationRegistrar.messenger()
    let channel = FlutterMethodChannel(
      name: "kartholder/card_audio",
      binaryMessenger: messenger,
      codec: FlutterStandardMethodCodec.sharedInstance(),
      taskQueue: messenger.makeBackgroundTaskQueue?()
    )
    var samples = [String: AVAudioPlayer]()
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "prepare":
        samples.removeAll()
        // Ambient respects the silent switch and lets other audio keep playing.
        do {
          try AVAudioSession.sharedInstance().setCategory(.ambient)
        } catch {
          result(nil)
          return
        }
        for path in call.arguments as? [String] ?? [] {
          let key = FlutterDartProject.lookupKey(forAsset: path)
          guard let url = Bundle.main.url(forResource: key, withExtension: nil),
                let player = try? AVAudioPlayer(contentsOf: url) else { continue }
          player.enableRate = true
          player.prepareToPlay()
          samples[path] = player
        }
      case "play":
        if let args = call.arguments as? [String: Any],
           let path = args["asset"] as? String, let player = samples[path],
           let volume = args["volume"] as? Double, let rate = args["rate"] as? Double {
          player.volume = Float(volume)
          player.rate = Float(rate)
          player.currentTime = 0
          player.play()
        }
      case "dispose":
        samples.removeAll()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }
}
