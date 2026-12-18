import SwiftUI

@main
struct FlightLabApp: App {
    @State private var model = GameModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}
