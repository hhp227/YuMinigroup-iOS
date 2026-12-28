//
//  ReadStatus.swift
//  YuMinigroup
//
//  Android의 dto.ReadStatus 대응 — 채팅방 참여자가 어디까지 읽었는지 나타낸다.
//  메시지 key(pushId)는 보낸 순서대로 커지므로, 마지막으로 읽은 key보다 큰 메시지는 안 읽은 것이다.
//

import Foundation

struct ReadStatus {
    // 읽음 기록을 남기기 시작한 시각(2026-12-28 00:00 KST). 그 전 메시지는 읽었는지 알 수 없어 표시하지 않는다
    private static let startTimestamp: Int64 = 1798383600000

    // 참여자 uid와 참여한 시각
    let joinTimes: [String: Int64]

    // 참여자 uid와 마지막으로 읽은 메시지 key
    let lastReadKeys: [String: String]

    // 보낸 사람과 지금 보고 있는 나를 빼고, 메시지를 보낸 뒤에 참여한 사람도 뺀다
    func unreadCount(key: String, from: String?, timestamp: Int64, currentUserUid: String?) -> Int {
        return joinTimes.filter { uid, joinTime in
            uid != currentUserUid && ReadStatus.isUnread(key: key, from: from, timestamp: timestamp, uid: uid, joinTime: joinTime, lastReadKey: lastReadKeys[uid])
        }.count
    }

    // uid인 사람이 이 메시지를 아직 읽지 않았으면 true. lastReadKey는 한 번도 읽은 적이 없으면 nil이다
    static func isUnread(key: String, from: String?, timestamp: Int64, uid: String, joinTime: Int64, lastReadKey: String?) -> Bool {
        return timestamp >= startTimestamp && timestamp >= joinTime && uid != from && (lastReadKey ?? "") < key
    }
}
