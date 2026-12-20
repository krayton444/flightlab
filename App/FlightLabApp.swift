import SwiftUI
import UIKit

@main
struct FlightLabApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = GameModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if let standIn = DuoStandIn.shared {
                    DuoStandInView(model: model, standIn: standIn)
                } else {
                    ContentView(model: model)
                }
            }
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
            .task { DemoOrientation.apply() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if let forced = DemoOrientation.mask { return forced }
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }
}

/// CI only: `-FLOrientation portrait|landscape` pins the interface to one
/// orientation, because a simulator on a build server can't be turned by
/// hand. Not reachable in normal use.
@MainActor
enum DemoOrientation {
    static var mask: UIInterfaceOrientationMask? {
        switch UserDefaults.standard.string(forKey: "FLOrientation") {
        case "portrait": .portrait
        case "landscape": .landscapeRight
        default: nil
        }
    }

    static func apply() {
        guard let mask,
              let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
            print("FLOrientation: \(error.localizedDescription)")
        }
    }
}
