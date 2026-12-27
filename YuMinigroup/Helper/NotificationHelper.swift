//
//  NotificationHelper.swift
//  YuMinigroup
//
//  Android helper.NotificationHelper + app.NotificationMessagingService 대응 — 푸시 등록/수신/탭 처리.
//

import UIKit
import Combine
import UserNotifications
import FirebaseMessaging

final class NotificationHelper: NSObject {
    static let shared = NotificationHelper()

    // 사용자가 누른 푸시. 메인화면이 준비되면 꺼내서 해당 화면을 연다
    @Published private(set) var pushedNotification: NotificationItem?

    // 지금 화면에 보이는 채팅방(그룹 key 또는 상대 uid)
    private var openChatRoom: String?

    static func chatKey(receiver: String) -> String {
        return "chat_\(receiver)"
    }

    // 앱 시작 시 호출 — 푸시로 앱이 켜진 경우도 받으려면 실행이 끝나기 전에 delegate를 지정해야 한다
    func configure() {
        UNUserNotificationCenter.current().delegate = self
        if FirebaseRef.isConfigured {
            Messaging.messaging().delegate = self
        }
    }

    // 로그인 후 메인화면에서 호출 — 권한을 묻고 푸시를 받을 기기로 등록한다
    func register() {
        guard FirebaseRef.isConfigured, let uid = PreferenceManager.shared.user?.uid else {
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
        NotificationRepository().registerToken(uid: uid)
    }

    // 로그아웃 직전에 호출
    func unregister() {
        pushedNotification = nil
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        if FirebaseRef.isConfigured, let uid = PreferenceManager.shared.user?.uid {
            NotificationRepository().unregisterToken(uid: uid)
        }
    }

    func enterChatRoom(_ receiver: String) {
        openChatRoom = receiver
        removeDeliveredNotification(key: NotificationHelper.chatKey(receiver: receiver))
    }

    func leaveChatRoom(_ receiver: String) {
        if openChatRoom == receiver {
            openChatRoom = nil
        }
    }

    func removeDeliveredNotification(key: String) {
        let center = UNUserNotificationCenter.current()

        center.getDeliveredNotifications { notifications in
            let identifiers = notifications.map { $0.request }.filter { $0.content.userInfo["key"] as? String == key }.map { $0.identifier }

            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
    }

    // 이미 보고 있는 채팅방의 푸시를 눌렀다면 새로 열지 않는다
    func takePushedNotification() -> NotificationItem? {
        guard let item = pushedNotification else {
            return nil
        }
        pushedNotification = nil
        return item.type == NotificationItem.typeChat && item.targetId == openChatRoom ? nil : item
    }
}

extension NotificationHelper: UNUserNotificationCenterDelegate {
    // 앱을 보고 있을 때 — 열려 있는 채팅방의 메시지와 다른 계정의 알림은 표시하지 않는다
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let userInfo = notification.request.content.userInfo

        DispatchQueue.main.async {
            let isOpenChatRoom = userInfo["type"] as? String == NotificationItem.typeChat && userInfo["targetId"] as? String == self.openChatRoom

            completionHandler(!self.isForCurrentUser(userInfo) || isOpenChatRoom ? [] : [.banner, .list, .sound])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo

        DispatchQueue.main.async {
            if self.isForCurrentUser(userInfo), let key = userInfo["key"] as? String, let notificationItem = NotificationItem(key: key, dictionary: userInfo as? [String: Any]) {
                self.pushedNotification = notificationItem
            }
            completionHandler()
        }
    }

    private func isForCurrentUser(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard let uid = PreferenceManager.shared.user?.uid else {
            return false
        }
        return userInfo["uid"] as? String == uid
    }
}

extension NotificationHelper: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        if let fcmToken = fcmToken, let uid = PreferenceManager.shared.user?.uid {
            NotificationRepository().registerToken(uid: uid, token: fcmToken)
        }
    }
}
