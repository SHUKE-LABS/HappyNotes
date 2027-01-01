import Flutter
import UIKit
import UniformTypeIdentifiers

/// Exposes the system paste button to Flutter. A tap on a `UIPasteControl` is
/// the user's consent, so iOS hands over the clipboard without asking.
enum PasteControl {
  static let identifier = "happynotes/paste_control"

  static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    FlutterMethodChannel(name: identifier, binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "isSupported" else {
          result(FlutterMethodNotImplemented)
          return
        }
        if #available(iOS 16.0, *) {
          result(true)
        } else {
          result(false)
        }
      }

    if #available(iOS 16.0, *) {
      registrar.register(PasteControlFactory(messenger: messenger), withId: identifier)
    }
  }
}

@available(iOS 16.0, *)
private final class PasteControlFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    let channel = FlutterMethodChannel(
      name: "\(PasteControl.identifier)_\(viewId)", binaryMessenger: messenger)
    return PasteControlPlatformView(
      view: PasteTargetView(frame: frame, params: args as? [String: Any] ?? [:], channel: channel))
  }
}

@available(iOS 16.0, *)
private final class PasteControlPlatformView: NSObject, FlutterPlatformView {
  private let targetView: PasteTargetView

  init(view: PasteTargetView) {
    targetView = view
  }

  func view() -> UIView { targetView }
}

/// Hosts the paste control and receives what the user pastes.
@available(iOS 16.0, *)
private final class PasteTargetView: UIView {
  // The types, and their order, match the reader in clipboard_service.dart.
  private static let imageTypes: [UTType] = [.png, .jpeg, .gif, .webP, .tiff, .bmp]
  private static let textTypes: [UTType] = [.utf8PlainText, .plainText]

  /// The system draws the icon a moment after the control appears, and now and
  /// then not at all. A new control gets another chance to be drawn.
  private static let drawCheckDelay: TimeInterval = 1.5
  private static let drawAttempts = 3

  private let channel: FlutterMethodChannel
  private let configuration = UIPasteControl.Configuration()
  private var control: UIPasteControl
  private var failedDrawChecks = 0
  private var drawCheck: DispatchWorkItem?
  private var isLoading = false

  init(frame: CGRect, params: [String: Any], channel: FlutterMethodChannel) {
    self.channel = channel

    configuration.displayMode = .iconOnly
    configuration.baseForegroundColor = Self.color(params["foreground"])
    configuration.baseBackgroundColor = Self.color(params["background"])
    control = UIPasteControl(configuration: configuration)

    super.init(frame: frame)

    let acceptedTypes = Self.imageTypes + [.html] + Self.textTypes
    pasteConfiguration = UIPasteConfiguration(
      acceptableTypeIdentifiers: acceptedTypes.map(\.identifier))

    showControl()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  private func showControl() {
    // The other toolbar icons do not grow with the text size either. An icon too
    // big for its button leaves it blank and dead.
    control.maximumContentSizeCategory = .large
    control.target = self
    control.frame = bounds
    control.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(control)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    drawCheck?.cancel()
    guard window != nil else { return }
    failedDrawChecks = 0
    scheduleDrawCheck()
  }

  private func scheduleDrawCheck() {
    let check = DispatchWorkItem { [weak self] in self?.checkDrawn() }
    drawCheck = check
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.drawCheckDelay, execute: check)
  }

  /// iOS refuses to draw a control that it finds too small or covered, and says
  /// nothing. The app then sees an ordinary placeholder image, or no content, in
  /// the layer where the system's own drawing belongs.
  private func checkDrawn() {
    guard let window else { return }
    // Nothing is drawn while the app is inactive or the button is scrolled away.
    guard UIApplication.shared.applicationState == .active,
      convert(bounds, to: nil).intersects(window.bounds)
    else {
      scheduleDrawCheck()
      return
    }
    let contents = control.layer.sublayers?.compactMap { $0.contents as CFTypeRef? } ?? []
    guard !contents.contains(where: { CFGetTypeID($0) != CGImage.typeID }) else { return }

    failedDrawChecks += 1
    guard failedDrawChecks == Self.drawAttempts else {
      control.removeFromSuperview()
      control = UIPasteControl(configuration: configuration)
      showControl()
      scheduleDrawCheck()
      return
    }
    channel.invokeMethod(
      "notDrawn",
      arguments: "size \(control.bounds.size), wants \(control.intrinsicContentSize), "
        + "layers \(control.layer.sublayers?.count ?? 0), contents \(contents.count), "
        + "iOS \(UIDevice.current.systemVersion)")
  }

  override func paste(itemProviders: [NSItemProvider]) {
    guard !isLoading else { return }
    isLoading = true
    Task { @MainActor in
      let image = await Self.firstData(in: itemProviders, types: Self.imageTypes)
      let html = await Self.firstData(in: itemProviders, types: [.html])
      let text = await Self.firstData(in: itemProviders, types: Self.textTypes)

      var content: [String: Any] = [:]
      content["image"] = image.map { FlutterStandardTypedData(bytes: $0) }
      content["html"] = html.flatMap(Self.decode)
      content["text"] = text.flatMap(Self.decode)
      channel.invokeMethod("paste", arguments: content)
      isLoading = false
    }
  }

  /// The first non-empty data, trying each type in order across all items.
  private static func firstData(in providers: [NSItemProvider], types: [UTType]) async -> Data? {
    for type in types {
      for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
        if let data = await load(type, from: provider), !data.isEmpty {
          return data
        }
      }
    }
    return nil
  }

  private static func load(_ type: UTType, from provider: NSItemProvider) async -> Data? {
    await withCheckedContinuation { continuation in
      _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
        continuation.resume(returning: data)
      }
    }
  }

  private static func decode(_ data: Data) -> String? {
    String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
  }

  private static func color(_ value: Any?) -> UIColor? {
    guard let argb = (value as? NSNumber)?.uint32Value else { return nil }
    func component(_ shift: UInt32) -> CGFloat { CGFloat((argb >> shift) & 0xFF) / 255 }
    return UIColor(
      red: component(16), green: component(8), blue: component(0), alpha: component(24))
  }
}
