import SwiftUI
import FirebaseCore

@main
struct YuMinigroupApp: App {
    init() {
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        NetworkStatusBanner.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
