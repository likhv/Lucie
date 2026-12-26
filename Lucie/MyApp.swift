import SwiftUI

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                // Load the 3D mood blossom's shader up front, so it appears
                // instantly in the mood widget and on the Brain screen.
                // Off the main thread: first touch of RealityKit costs ~0.7s.
                .task {
                    await Task.detached(priority: .utility) {
                        MoodBlossomGeometry.prewarm()
                    }.value
                }
        }
    }
}
