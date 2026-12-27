//
//  NotificationItem.swift
//  YuMinigroup
//
//  Android dto/NotificationItem.java 대응 — 서버(Cloud Functions)가 저장하는 알림.
//

import Foundation

struct NotificationItem: Identifiable, Hashable {
    static let typeChat = "CHAT"
    static let typeReply = "REPLY"

    var key: String           // Firebase key
    var type: String
    var title, body, fromUserId, fromUserName: String
    var targetId: String      // REPLY는 게시글 key, CHAT은 채팅 상대(그룹 key 또는 uid)
    var groupKey, groupName: String
    var groupChat: Bool
    var read: Bool
    var timestamp: Date

    var id: String { key }

    // 데이터베이스와 푸시가 같은 필드를 쓴다. 푸시는 모든 값이 문자열로 온다.
    init?(key: String, dictionary: [String: Any]?) {
        guard let dictionary = dictionary,
              let type = dictionary["type"] as? String,
              let targetId = dictionary["targetId"] as? String else {
            return nil
        }
        self.key = key
        self.type = type
        self.targetId = targetId
        title = dictionary["title"] as? String ?? ""
        body = dictionary["body"] as? String ?? ""
        fromUserId = dictionary["fromUserId"] as? String ?? ""
        fromUserName = dictionary["fromUserName"] as? String ?? ""
        groupKey = dictionary["groupKey"] as? String ?? ""
        groupName = dictionary["groupName"] as? String ?? ""
        groupChat = dictionary["groupChat"] as? Bool ?? (dictionary["groupChat"] as? String == "true")
        read = dictionary["read"] as? Bool ?? false
        timestamp = Date(timeIntervalSince1970: ((dictionary["timestamp"] as? NSNumber)?.doubleValue ?? 0) / 1000)
    }
}
