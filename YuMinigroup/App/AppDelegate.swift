//
//  AppDelegate.swift
//  YuMinigroup
//
//  APNs 토큰을 FCM에 넘기고 앱 전체 UIKit 스타일을 정하는 AppDelegate — SwiftUI App에는 이 콜백이 없다.
//

import UIKit
import FirebaseMessaging

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NavigationBarStyle.configure()
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        if FirebaseRef.isConfigured {
            Messaging.messaging().apnsToken = deviceToken
        }
    }
}
