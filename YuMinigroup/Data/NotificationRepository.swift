//
//  NotificationRepository.swift
//  YuMinigroup
//
//  NotificationRemoteDataSource를 그대로 위임하는 패스스루 — ChatRepository.swift와 동일한 경계 계층.
//

import Foundation

final class NotificationRepository {
    private let remote = NotificationRemoteDataSource()

    func observeNotifications(uid: String, completion: @escaping (Resource<[NotificationItem]>) -> Void) {
        remote.observeNotifications(uid: uid, completion: completion)
    }

    func keepAsRead(uid: String, key: String) {
        remote.keepAsRead(uid: uid, key: key)
    }

    func removeObserver() {
        remote.removeObserver()
    }

    func markAsRead(uid: String, key: String) {
        remote.markAsRead(uid: uid, key: key)
    }

    func registerToken(uid: String) {
        remote.registerToken(uid: uid)
    }

    func registerToken(uid: String, token: String) {
        remote.registerToken(uid: uid, token: token)
    }

    func unregisterToken(uid: String) {
        remote.unregisterToken(uid: uid)
    }
}
