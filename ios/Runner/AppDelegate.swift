import Flutter
import QuickLook
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, QLPreviewControllerDataSource {
  private var previewURL: URL?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "daydock/attachments",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "preview" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self, let path = call.arguments as? String else {
        result(FlutterError(code: "invalid_attachment", message: nil, details: nil))
        return
      }
      self.showPreview(path: path, result: result)
    }
  }

  private func showPreview(path: String, result: FlutterResult) {
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    let root = support?.appendingPathComponent("task-attachments").resolvingSymlinksInPath()
    guard let root, url.path.hasPrefix(root.path + "/"),
          FileManager.default.isReadableFile(atPath: url.path),
          QLPreviewController.canPreview(url as NSURL),
          let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
          var presenter = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
      result(FlutterError(code: "attachment_unavailable", message: nil, details: nil))
      return
    }
    while let presented = presenter.presentedViewController {
      presenter = presented
    }
    guard !(presenter is QLPreviewController) else {
      result(nil)
      return
    }
    previewURL = url
    let controller = QLPreviewController()
    controller.dataSource = self
    presenter.present(controller, animated: true)
    result(nil)
  }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
    return previewURL == nil ? 0 : 1
  }

  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
    return previewURL! as NSURL
  }
}
