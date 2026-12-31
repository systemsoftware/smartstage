import SwiftUI

@main
struct commithelpApp: App {
    var body: some Scene {
        WindowGroup("SmartStage") {
            ContentView()
        }
        .defaultSize(width: 480, height: 230)
        .windowResizability(.contentMinSize)
    }
}
