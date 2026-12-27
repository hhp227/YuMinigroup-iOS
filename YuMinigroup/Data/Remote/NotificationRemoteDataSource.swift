//
//  NotificationRemoteDataSource.swift
//  YuMinigroup
//
//  Android data/remote/NotificationRemoteDataSource.java 대응 — 알림 생성과 푸시 발송은 서버가 하고, 앱은
//  읽기와 읽음 처리만 한다. Firebase 미구성이면 조회는 빈 목록, 나머지는 아무 것도 하지 않는다.
//

import Foundation
import FirebaseDatabase
import FirebaseMessaging

final class NotificationRemoteDataSource {
    private var observedReference: DatabaseReference?
    private var observerHandle: DatabaseHandle?

    func observeNotifications(uid: String, completion: @escaping (Resource<[NotificationItem]>) -> Void) {
        completion(.loading)
        guard let root = FirebaseRef.database() else {
            completion(.success([]))
            return
        }
        observe(root.child("Notifications").child(uid), onChange: { snapshot in
            var items: [NotificationItem] = []

            for case let child as DataSnapshot in snapshot.children {
                if let item = NotificationItem(key: child.key, dictionary: child.value as? [String: Any]) {
                    items.append(item)
                }
            }
            completion(.success(items.sorted { $0.timestamp > $1.timestamp }))
        }, onCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // 채팅방을 보고 있는 동안 그 방의 알림이 새로 와도 읽음으로 유지한다.
    func keepAsRead(uid: String, key: String) {
        guard let root = FirebaseRef.database() else {
            return
        }
        observe(root.child("Notifications").child(uid).child(key), onChange: { snapshot in
            if snapshot.childSnapshot(forPath: "read").value as? Bool == false {
                snapshot.ref.child("read").setValue(true)
            }
        }, onCancel: { _ in })
    }

    func removeObserver() {
        if let handle = observerHandle {
            observedReference?.removeObserver(withHandle: handle)
        }
        observedReference = nil
        observerHandle = nil
    }

    func markAsRead(uid: String, key: String) {
        FirebaseRef.database()?.child("Notifications").child(uid).child(key).child("read").setValue(true)
    }

    // APNs 토큰을 아직 받지 못했으면 실패하고, 받은 뒤 MessagingDelegate로 다시 전달된다.
    func registerToken(uid: String) {
        guard FirebaseRef.isConfigured else {
            return
        }
        Messaging.messaging().token { token, _ in
            if let token = token {
                self.registerToken(uid: uid, token: token)
            }
        }
    }

    func registerToken(uid: String, token: String) {
        FirebaseRef.database()?.child("FcmTokens").child(uid).child(token).setValue(ServerValue.timestamp())
    }

    // 로그아웃한 기기로 이전 사용자의 푸시가 가지 않도록 토큰을 지운다.
    func unregisterToken(uid: String) {
        guard let root = FirebaseRef.database() else {
            return
        }
        Messaging.messaging().token { token, _ in
            if let token = token {
                root.child("FcmTokens").child(uid).child(token).removeValue()
                Messaging.messaging().deleteToken { _ in }
            }
        }
    }

    private func observe(_ reference: DatabaseReference,
                         onChange: @escaping (DataSnapshot) -> Void,
                         onCancel: @escaping (Error) -> Void) {
        removeObserver()
        observedReference = reference
        observerHandle = reference.observe(.value, with: onChange, withCancel: onCancel)
    }
}
