import SwiftUI

@main
struct TimeChimeApp: App {
    @State private var controller = ChimeController()

    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller)
                // Same language + region for the screen as for the spoken time.
                .environment(\.locale, AppLocale.current)
        }
    }
}
