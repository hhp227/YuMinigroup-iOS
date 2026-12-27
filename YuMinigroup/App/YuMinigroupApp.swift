import SwiftUI
import FirebaseCore

@main
struct YuMinigroupApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        NotificationHelper.shared.configure()
        NetworkStatusBanner.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
