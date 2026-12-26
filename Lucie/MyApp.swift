import SwiftUI

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                // Load the 3D mood blossom's shader up front, so it appears
                // instantly in the mood widget and on the Brain screen.
                // RealityKit must be set up on the main thread, so wait until
                // the first screen is up, then warm it (~0.7s on first touch).
                .task {
                    try? await Task.sleep(for: .seconds(1))
                    MoodBlossomGeometry.prewarm()
                }
        }
    }
}
