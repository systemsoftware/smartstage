import SwiftUI
import SwiftData

@main
struct SmartStageApp: App {
    var body: some Scene {
        WindowGroup("SmartStage") {
            ContentView()
        }
        .modelContainer(for: RecentRepo.self)
        .defaultSize(width: 680, height: 430)
        .windowResizability(.contentMinSize)
    }
}
