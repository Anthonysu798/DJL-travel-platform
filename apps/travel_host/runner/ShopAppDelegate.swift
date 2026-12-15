import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let links = ShopDestinations()

  func didInitializeImplicitFlutterEngine(_ bridge: FlutterImplicitEngineBridge) {
    if let registrar = bridge.pluginRegistry.registrar(forPlugin: "ShopDestinations") {
      registrar.addSceneDelegate(links)
      let channel = FlutterEventChannel(
        name: "com.djltravel.qa.shop/destinations", binaryMessenger: registrar.messenger())
      channel.setStreamHandler(links)
    }
    GeneratedPluginRegistrant.register(with: bridge.pluginRegistry)
  }
}

/// Shop QA only. The scene may arrive before Dart has rendered anything.
/// Hold at most one public tab. Never store, log or forward the raw URL.
private final class ShopDestinations: NSObject, FlutterSceneLifeCycleDelegate, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var pending: String?

  private func receive(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard contexts.count == 1, let url = contexts.first?.url else { return false }
    let path: String
    switch url.absoluteString {
    case "djltravelqa://shop/travel", "djltravelqa://shop/travel/home": path = "/travel/home"
    case "djltravelqa://shop/travel/explore": path = "/travel/explore"
    case "djltravelqa://shop/travel/trips": path = "/travel/trips"
    case "djltravelqa://shop/travel/profile": path = "/travel/profile"
    default: return false
    }
    if let sink = sink {
      sink(path)
    } else {
      pending = path
    }
    return true
  }

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    receive(connectionOptions?.urlContexts ?? [])
  }

  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) -> Bool {
    receive(contexts)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError? {
    sink = events
    if let destination = pending {
      pending = nil
      events(destination)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}
