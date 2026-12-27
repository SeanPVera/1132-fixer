import SwiftUI

@main
struct FixerApp: App {
    @StateObject private var session = ZoomSession()

    var body: some Scene {
        WindowGroup {
            HomeView(session: session)
                .preferredColorScheme(.dark)
                .tint(Theme.Colors.primary)
        }
    }
}
