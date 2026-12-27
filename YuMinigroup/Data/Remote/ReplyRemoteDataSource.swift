//
//  ReplyRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.ReplyRemoteDataSource 대응 — 댓글 CRUD(Firebase Replys/{articleKey}). LMS가 폐쇄되어
//  HTML 파싱 구현을 Android와 같은 Firebase 구현으로 바꿨다. 댓글이 여기에 저장되어야 서버가 게시글
//  작성자에게 알림을 보낸다. ReplyItem.id는 Firebase key와 같다.
//
//  articleKey가 없는 게시글(LMS에만 있던 글)이나 Firebase 미구성이면 조회는 빈 목록, 쓰기는 에러로 끝낸다.
//

import Foundation
import FirebaseDatabase

final class ReplyRemoteDataSource {
    private let articleKey: String?

    init(articleKey: String?) {
        self.articleKey = articleKey
    }

    private var replysRef: DatabaseReference? {
        guard let articleKey = articleKey else {
            return nil
        }
        return FirebaseRef.database()?.child("Replys").child(articleKey)
    }

    func fetchReplys(completion: @escaping (Resource<[ReplyItem]>) -> Void) {
        completion(.loading)
        guard let ref = replysRef else {
            completion(.success([]))
            return
        }
        ref.observeSingleEvent(of: .value, with: { snapshot in
            let currentUid = PreferenceManager.shared.user?.uid
            var replys: [ReplyItem] = []

            for case let child as DataSnapshot in snapshot.children {
                guard let map = child.value as? [String: Any] else {
                    continue
                }
                let uid = map["uid"] as? String ?? ""

                replys.append(ReplyItem(
                    id: child.key,
                    key: child.key,
                    uid: uid,
                    name: map["name"] as? String ?? "",
                    reply: map["reply"] as? String ?? "",
                    date: map["date"] as? String,
                    timestamp: (map["timestamp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) },
                    isAuth: !uid.isEmpty && uid == currentUid
                ))
            }
            completion(.success(replys))
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    func addReply(text: String, completion: @escaping (Resource<[ReplyItem]>) -> Void) {
        completion(.loading)
        guard let ref = replysRef, let user = PreferenceManager.shared.user, let uid = user.uid else {
            completion(.error("댓글을 등록하지 못했습니다."))
            return
        }
        let map: [String: Any] = [
            "uid": uid,
            "name": user.name ?? "",
            "reply": text,
            "timestamp": Int64(Date().timeIntervalSince1970 * 1000)
        ]

        ref.childByAutoId().setValue(map) { error, _ in
            self.finishWriting(error, completion: completion)
        }
    }

    func setReply(replyId: String, text: String, completion: @escaping (Resource<Bool>) -> Void) {
        completion(.loading)
        guard let ref = replysRef else {
            completion(.error("댓글을 수정하지 못했습니다."))
            return
        }
        ref.child(replyId).updateChildValues(["reply": text]) { error, _ in
            if let error = error {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(true))
            }
        }
    }

    func removeReply(replyId: String, completion: @escaping (Resource<[ReplyItem]>) -> Void) {
        completion(.loading)
        guard let ref = replysRef else {
            completion(.error("댓글을 삭제하지 못했습니다."))
            return
        }
        ref.child(replyId).removeValue { error, _ in
            self.finishWriting(error, completion: completion)
        }
    }

    // 쓰기가 끝나면 최신 목록을 다시 읽어 돌려준다.
    private func finishWriting(_ error: Error?, completion: @escaping (Resource<[ReplyItem]>) -> Void) {
        if let error = error {
            completion(.error(error.localizedDescription))
        } else {
            fetchReplys(completion: completion)
        }
    }
}
