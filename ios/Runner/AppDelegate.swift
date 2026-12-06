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
    engineBridge.pluginRegistry.registrar(forPlugin: "GalinkaHintSwitch")?
      .register(HintSwitchFactory(), withId: "galinka/hint-switch")
  }
}

/// Подсказка «включите тумблер»: настоящий системный UISwitch — выглядит ровно как в Настройках этой iOS.
final class HintSwitchFactory: NSObject, FlutterPlatformViewFactory {
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    HintSwitch(still: (args as? [String: Any])?["still"] as? Bool ?? false)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
}

final class HintSwitch: NSObject, FlutterPlatformView {
  private let box = UIView()
  private let toggle = UISwitch()
  private var timer: Timer?

  /// still — «Уменьшить движение»: тумблер просто включён.
  init(still: Bool) {
    super.init()
    toggle.isUserInteractionEnabled = false
    toggle.translatesAutoresizingMaskIntoConstraints = false
    box.addSubview(toggle)
    NSLayoutConstraint.activate([
      toggle.centerXAnchor.constraint(equalTo: box.centerXAnchor),
      toggle.centerYAnchor.constraint(equalTo: box.centerYAnchor),
    ])
    if still {
      toggle.isOn = true
      return
    }
    // Включён дольше, чем выключен: глаз успевает заметить нужное положение.
    timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
  }

  private var ticks = 0

  private func tick() {
    ticks = (ticks + 1) % 15 // цикл 3 с
    if ticks == 4 { toggle.setOn(true, animated: true) }
    if ticks == 13 { toggle.setOn(false, animated: true) }
  }

  func view() -> UIView { box }

  deinit { timer?.invalidate() }
}
