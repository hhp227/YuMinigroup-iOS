import SwiftUI
import FirebaseCore
import GoogleMobileAds

@main
struct YuMinigroupApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        MobileAds.shared.start(completionHandler: nil)
        NotificationHelper.shared.configure()
        NetworkStatusBanner.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
