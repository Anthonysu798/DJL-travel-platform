import Flutter
import ObjectiveC
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    StatusBarTap.reachFlutterFromEveryScrollView()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

/// The iOS status bar tap reaches Flutter on the first tap (PM decision 123).
///
/// UIKit sends the tap to the scroll view nearest the status bar. Flutter's
/// engine keeps a hidden one that forwards the tap to the framework as a
/// touch at the top of the screen, where the app's shell scrolls the page
/// shown. When the accessibility bridge is on (always on the simulator, and
/// with VoiceOver, Switch Control or Speak Screen on a device), the engine
/// also mirrors every scrollable of the page as a UIScrollView of its own.
/// Explore's page runs under the status bar, so its mirror is the nearest:
/// UIKit scrolled that invisible mirror instead, and only the next tap,
/// with the mirror already at its top, reached Flutter. Every mirror now
/// hands the tap to the engine's own path instead, so whichever scroll view
/// UIKit picks, Flutter gets the tap, and the mirror itself never moves.
enum StatusBarTap {
  private typealias ShouldScrollToTop = @convention(c) (AnyObject, Selector, UIScrollView) -> Bool

  static func reachFlutterFromEveryScrollView() {
    guard let mirror = NSClassFromString("FlutterSemanticsScrollView") else { return }
    let selector = #selector(UIScrollViewDelegate.scrollViewShouldScrollToTop(_:))
    let forward: @convention(block) (AnyObject, UIScrollView) -> Bool = { _, scrollView in
      var responder: UIResponder? = scrollView.next
      while let current = responder {
        if let flutter = current as? FlutterViewController,
          flutter.responds(to: selector),
          let implementation = flutter.method(for: selector)
        {
          let shouldScrollToTop = unsafeBitCast(implementation, to: ShouldScrollToTop.self)
          // The engine sends the tap to Flutter and answers false.
          return shouldScrollToTop(flutter, selector, scrollView)
        }
        responder = current.next
      }
      return false
    }
    // Added only where the engine has none of its own.
    class_addMethod(mirror, selector, imp_implementationWithBlock(forward), "B@:@")
  }
}
