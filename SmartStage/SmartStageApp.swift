import SwiftUI

@main
struct SmartStageApp: App {
    var body: some Scene {
        WindowGroup("SmartStage") {
            ContentView()
        }
        .defaultSize(width: 680, height: 430)
        .windowResizability(.contentMinSize)
    }
}
