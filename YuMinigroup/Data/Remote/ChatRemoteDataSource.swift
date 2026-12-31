//
//  ChatRemoteDataSource.swift
//  YuMinigroup
//
//  Android data/remote/ChatRemoteDataSource.java 대응 — Firebase Realtime Database "Messages" 노드
//  CRUD/관찰. 경로 규약(스펙 §3.5): 그룹은 Messages/{groupKey}/{pushId}, 1:1은
//  Messages/{내uid}/{상대uid}/{pushId}이고 전송 시 Messages/{상대uid}/{내uid}/{pushId}에도 동일
//  pushId로 원자 미러 기록한다.
//
//  FirebaseRef.database()가 nil(GoogleService-Info.plist 미구성)이면 조회는 빈 배열/nil로,
//  관찰/전송은 아무 것도 하지 않고 nil을 돌려준다 — GroupRemoteDataSource와 동일한 무병합 관례.
//
//  updateChildren(Android/Web API명)은 Firebase iOS SDK에서 updateChildValues다(GroupRemoteDataSource.
//  insertGroupToFirebase, 자매 KnuMiniGroup-iOS ChatRemoteDataSource.sendMessage와 동일 선례) —
//  1:1 전송의 양쪽 경로 원자 기록에 이 API를 쓴다.
//
//  observeNewMessages/removeObserver는 같은 threadRef(경로만, 쿼리 필터 없이)로 handle을 등록/해제한다
//  (KnuMiniGroup-iOS가 필터 적용 전 bare reference를 저장해두고 그 reference로 removeObserver를 호출하는
//  것과 동일한 원리 — Firebase 리스너 해제는 핸들이 등록된 경로 노드 기준이라 쿼리 필터(queryStarting 등)
//  유무와 무관하게 같은 경로의 참조면 충분하다). afterKey가 있으면 queryStarting(atValue:)를 쓰는데
//  이는 inclusive라 재생분(afterKey 자신)이 다시 올 수 있다 — 호출부(Task 8, ChatViewModel)가 key로
//  중복 제거한다(스펙 §3.5 "전송: ... childAdded 수신분과 key로 중복 제거").
//
//  Task 10: fetchChatRooms(ChatListView 전용, Android fetchChatRoomList 대응)를 추가한다.
//  그룹채팅방(UserGroupList equalTo(true) 병합)과 1:1을 DispatchGroup fan-in으로 병합한다 —
//  GroupRemoteDataSource.fetchGroups의 remaining 카운터 관례를 그대로
//  재사용한다(파일 하단 "MARK: - 채팅방 목록" 참고). Task 12(3차): 1:1은 REST shallow(?shallow=true)로
//  상대 uid만 얕게 열거한 뒤 상대별 queryLimited(toLast: 10) SDK 조회로 전환했다(구현은
//  fetchDirectChatRooms) — 실패 시 옛 전체 조회(fallbackFullRead)로 기능 무손실 강등.
//

import Foundation
import FirebaseAuth
import FirebaseDatabase
import FirebaseStorage

final class ChatRemoteDataSource {
    // 채팅 목록에서 안 읽은 메시지를 세는 범위. 화면에는 99+까지만 표시한다
    private static let unreadLimit: UInt = 100

    // 기본값(10분)이면 연결이 끊겼을 때 전송 중 상태가 너무 오래 이어진다
    private static let maxUploadRetryTime: TimeInterval = 60

    // Content-Disposition 헤더에 그대로 쓸 수 있는 글자. 나머지는 퍼센트 인코딩한다
    private static let fileNameCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._")

    private var readStatusObservers = [(reference: DatabaseReference, handle: DatabaseHandle)]()

    // 채팅 목록이 구독 중인 곳. 그룹 채팅방은 그룹 key별로, 나머지는 따로 모은다
    private var chatRoomListObservers = [(query: DatabaseQuery, handle: DatabaseHandle)]()

    private var groupChatRoomObservers = [String: [(query: DatabaseQuery, handle: DatabaseHandle)]]()

    var isAvailable: Bool {
        FirebaseRef.isConfigured
    }

    // key 오름차순(오래된→최신) 반환. cursor 있으면 endAt(cursor) — inclusive라 호출부가 중복 제거.
    func fetchMessages(currentUid: String,
                        receiver: String,
                        isGroupChat: Bool,
                        cursor: String?,
                        limit: Int,
                        completion: @escaping (Result<[MessageItem], Error>) -> Void) {
        guard let ref = threadRef(currentUid: currentUid, receiver: receiver, isGroupChat: isGroupChat) else {
            completion(.success([]))
            return
        }
        var query: DatabaseQuery = ref.queryOrderedByKey()

        if let cursor = cursor {
            query = query.queryEnding(atValue: cursor)
        }
        query = query.queryLimited(toLast: UInt(limit))

        query.observeSingleEvent(of: .value, with: { snapshot in
            var items: [MessageItem] = []

            for case let child as DataSnapshot in snapshot.children {
                if let item = ChatRemoteDataSource.decode(child) {
                    items.append(item)
                }
            }
            completion(.success(items))
        }, withCancel: { error in
            completion(.failure(error))
        })
    }

    // afterKey 있으면 queryStarting(atValue:) — inclusive 재생분은 호출부가 key로 중복 제거. 미구성 시 nil.
    func observeNewMessages(currentUid: String,
                             receiver: String,
                             isGroupChat: Bool,
                             afterKey: String?,
                             onMessage: @escaping (MessageItem) -> Void) -> UInt? {
        guard let ref = threadRef(currentUid: currentUid, receiver: receiver, isGroupChat: isGroupChat) else {
            return nil
        }
        let query: DatabaseQuery

        if let afterKey = afterKey {
            query = ref.queryOrderedByKey().queryStarting(atValue: afterKey)
        } else {
            query = ref
        }

        // Firebase 콜백은 메인 큐에서 호출되므로 별도 디스패치 없이 그대로 onMessage에 전달한다.
        return query.observe(.childAdded, with: { snapshot in
            if let item = ChatRemoteDataSource.decode(snapshot) {
                onMessage(item)
            }
        })
    }

    func removeObserver(currentUid: String, receiver: String, isGroupChat: Bool, handle: UInt) {
        guard let ref = threadRef(currentUid: currentUid, receiver: receiver, isGroupChat: isGroupChat) else {
            return
        }
        ref.removeObserver(withHandle: handle)
    }

    // 참여자들이 어디까지 읽었는지 실시간 수신한다. 읽지 못하면 알리지 않아 안 읽은 사람 수만 표시되지 않는다
    func observeReadStatus(currentUid: String, receiver: String, isGroupChat: Bool, onChange: @escaping (ReadStatus) -> Void) {
        removeReadStatusObserver()
        if let root = FirebaseRef.database(), !currentUid.isEmpty, !receiver.isEmpty {
            let readReference = root.child("Messages").child("reads").child(receiver)

            if isGroupChat {
                // 멤버와 읽은 위치를 모두 받은 뒤부터 알린다
                var joinTimes: [String: Int64]?
                var lastReadKeys: [String: String]?
                let notify = {
                    if let joinTimes = joinTimes, let lastReadKeys = lastReadKeys {
                        onChange(ReadStatus(joinTimes: joinTimes, lastReadKeys: lastReadKeys))
                    }
                }

                addReadStatusObserver(root.child("Groups").child(receiver)) { dataSnapshot in
                    var newJoinTimes = [String: Int64]()

                    for case let snapshot as DataSnapshot in dataSnapshot.childSnapshot(forPath: "members").children {
                        // 값이 false면 아직 가입 승인을 기다리는 사람이다
                        if snapshot.value as? Bool == true {
                            let joinTime = dataSnapshot.childSnapshot(forPath: "joinTimes/\(snapshot.key)").value as? NSNumber

                            newJoinTimes[snapshot.key] = joinTime?.int64Value ?? 0
                        }
                    }
                    joinTimes = newJoinTimes
                    notify()
                }
                addReadStatusObserver(readReference) { dataSnapshot in
                    var newLastReadKeys = [String: String]()

                    for case let snapshot as DataSnapshot in dataSnapshot.children {
                        newLastReadKeys[snapshot.key] = snapshot.value as? String
                    }
                    lastReadKeys = newLastReadKeys
                    notify()
                }
            } else {
                addReadStatusObserver(readReference.child(currentUid)) { dataSnapshot in
                    let lastReadKeys = (dataSnapshot.value as? String).map { [receiver: $0] } ?? [:]

                    onChange(ReadStatus(joinTimes: [receiver: 0], lastReadKeys: lastReadKeys))
                }
            }
        }
    }

    private func addReadStatusObserver(_ reference: DatabaseReference, onValue: @escaping (DataSnapshot) -> Void) {
        readStatusObservers.append((reference, reference.observe(.value, with: onValue)))
    }

    func removeReadStatusObserver() {
        readStatusObservers.forEach { $0.reference.removeObserver(withHandle: $0.handle) }
        readStatusObservers.removeAll()
    }

    // messageKey까지 읽었다고 기록한다. reads는 채팅방이 아니라 읽음 기록을 모아 둔 칸이다.
    // 그 아래는 메시지와 같은 방식으로 그룹은 {그룹 key}/{읽은 사람}, 1:1은 {읽은 사람}/{상대}다
    func markAsRead(currentUid: String, receiver: String, isGroupChat: Bool, messageKey: String) {
        if let root = FirebaseRef.database(), !currentUid.isEmpty, !receiver.isEmpty {
            let reference = root.child("Messages").child("reads")

            (isGroupChat ? reference.child(receiver).child(currentUid) : reference.child(currentUid).child(receiver)).setValue(messageKey)
        }
    }

    // 채팅 이미지를 Storage에 올리고 다운로드 URL을 돌려준다
    func addChatImage(uid: String, imageData: Data, completion: @escaping (Result<String, Error>) -> Void) {
        let storageReference = createStorageReference(uid: uid, fileExtension: "jpg")
        let metadata = StorageMetadata()

        metadata.contentType = "image/jpeg"
        storageReference.putData(imageData, metadata: metadata) { _, error in
            ChatRemoteDataSource.fetchDownloadUrl(storageReference, uploadError: error, completion: completion)
        }
    }

    // 채팅 파일을 Storage에 올리고 다운로드 URL을 돌려준다
    func addChatFile(uid: String, file: LocalFile, completion: @escaping (Result<String, Error>) -> Void) {
        let storageReference = createStorageReference(uid: uid, fileExtension: file.url.pathExtension)
        let metadata = StorageMetadata()

        metadata.contentType = file.mimeType
        // 브라우저가 파일을 바로 열지 않고 원래 이름으로 내려받게 한다
        metadata.contentDisposition = "attachment; filename*=UTF-8''\(file.name.addingPercentEncoding(withAllowedCharacters: ChatRemoteDataSource.fileNameCharacters) ?? "file")"
        storageReference.putFile(from: file.url, metadata: metadata) { _, error in
            ChatRemoteDataSource.fetchDownloadUrl(storageReference, uploadError: error, completion: completion)
        }
    }

    // 새 폴더는 Storage 규칙을 따로 열어야 하므로 이미 쓰고 있는 유저별 이미지 폴더에 올린다
    private func createStorageReference(uid: String, fileExtension: String) -> StorageReference {
        let storage = Storage.storage()
        let isValidExtension = fileExtension.range(of: "^[A-Za-z0-9]{1,10}$", options: .regularExpression) != nil
        let fileName = "chat_\(Int64(Date().timeIntervalSince1970 * 1000))" + (isValidExtension ? "." + fileExtension : "")

        storage.maxUploadRetryTime = ChatRemoteDataSource.maxUploadRetryTime
        return storage.reference(withPath: "article_images").child(uid).child(fileName)
    }

    private static func fetchDownloadUrl(_ storageReference: StorageReference, uploadError: Error?, completion: @escaping (Result<String, Error>) -> Void) {
        if let uploadError = uploadError {
            completion(.failure(uploadError))
        } else {
            storageReference.downloadURL { url, error in
                DispatchQueue.main.async {
                    if let url = url {
                        completion(.success(url.absoluteString))
                    } else {
                        completion(.failure(error ?? AppError(message: "업로드에 실패했습니다.")))
                    }
                }
            }
        }
    }

    // push 선발급 key로 만든 로컬 MessageItem 반환(미구성/uid 없음 → nil). 1:1은 양쪽 경로 원자 미러 기록.
    @discardableResult
    func sendMessage(user: User, receiver: String, isGroupChat: Bool, text: String) -> MessageItem? {
        return sendMessage(user: user, receiver: receiver, isGroupChat: isGroupChat, text: text, type: "text", attachment: [:], onFailure: nil)
    }

    // 서버가 메시지를 거절하면 onFailure를 부른다.
    func sendImageMessage(user: User, receiver: String, isGroupChat: Bool, text: String, image: String, onFailure: @escaping (Error) -> Void) -> MessageItem? {
        return sendMessage(user: user, receiver: receiver, isGroupChat: isGroupChat, text: text, type: "image", attachment: ["image": image], onFailure: onFailure)
    }

    // 서버가 메시지를 거절하면 onFailure를 부른다.
    func sendFileMessage(user: User, receiver: String, isGroupChat: Bool, text: String, file: LocalFile, fileUrl: String, onFailure: @escaping (Error) -> Void) -> MessageItem? {
        return sendMessage(user: user, receiver: receiver, isGroupChat: isGroupChat, text: text, type: "file",
                           attachment: ["fileUrl": fileUrl, "fileName": file.name, "fileSize": file.size], onFailure: onFailure)
    }

    private func sendMessage(user: User, receiver: String, isGroupChat: Bool, text: String, type: String, attachment: [String: Any], onFailure: ((Error) -> Void)?) -> MessageItem? {
        guard let root = FirebaseRef.database(), let uid = user.uid else { return nil }
        let messagesRef = root.child("Messages")
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        var map: [String: Any] = ["from": uid, "name": user.name ?? "", "message": text,
                                  "type": type, "seen": false, "timestamp": timestamp]
        let completion: (Error?, DatabaseReference) -> Void = { error, _ in
            if let error = error {
                onFailure?(error)
            }
        }

        map.merge(attachment) { _, new in new }
        if isGroupChat {
            let ref = messagesRef.child(receiver).childByAutoId()

            guard let key = ref.key else { return nil }
            ref.setValue(map, withCompletionBlock: completion)
            return ChatRemoteDataSource.decode(key: key, map)
        }
        // 최종 리뷰 수정(Finding 2) — receiver == uid(자기 자신에게 1:1 전송)면 아래
        // updateChildValues 딕셔너리 리터럴의 두 키("\(receiver)/\(uid)/\(pushId)"와
        // "\(uid)/\(receiver)/\(pushId)")가 같은 문자열이 되어 런타임 트랩이 난다. 평소엔 UI가
        // isSelf로 이 진입 자체를 막지만, 레거시 Messages/{uid}/{uid} 스레드가 채팅 목록에 노출되면
        // 이 경로에 도달할 수 있어 방어적으로 조용히 실패 처리한다.
        guard receiver != uid else { return nil }
        guard let pushId = messagesRef.child(uid).child(receiver).childByAutoId().key else { return nil }
        messagesRef.updateChildValues(["\(receiver)/\(uid)/\(pushId)": map,   // 상대 쪽
                                        "\(uid)/\(receiver)/\(pushId)": map],  // 내 쪽 — 동일 pushId 원자 미러
                                      withCompletionBlock: completion)
        return ChatRemoteDataSource.decode(key: pushId, map)
    }

    // 1:1 채팅방에서 내 쪽 대화만 지운다. 상대방 쪽(Messages/{상대}/{나})은 건드리지 않는다.
    func leaveChatRoom(currentUid: String, receiver: String, completion: @escaping (Result<Void, Error>) -> Void) {
        // 빈 경로로 지우면 상위 노드가 통째로 지워진다.
        if !currentUid.isEmpty, !receiver.isEmpty,
           let ref = threadRef(currentUid: currentUid, receiver: receiver, isGroupChat: false) {
            ref.removeValue { error, _ in
                if let error = error {
                    completion(.failure(error))
                } else {
                    completion(.success(()))
                }
            }
        } else {
            completion(.failure(NSError(domain: "ChatRemoteDataSource", code: -1, userInfo: [NSLocalizedDescriptionKey: "채팅 대상 정보가 없습니다."])))
        }
    }

    // MARK: - 채팅방 목록 (Task 10, ChatListView 전용 조회 — 스펙 §3.6)

    // 그룹채팅방(UserGroupList equalTo(true) 병합)과 1:1(Messages/{uid} 1회 조회)을 DispatchGroup으로
    // 병렬 조회한 뒤 정렬해 돌려준다. Firebase 미구성/uid 없음이면 조회 자체를 생략하고 .success([]).
    // 가입한 그룹의 채팅방은 아직 메시지가 없어도 목록에 넣는다.
    func fetchChatRooms(currentUid: String, completion: @escaping (Result<[ChatRoomItem], Error>) -> Void) {
        guard let root = FirebaseRef.database() else {
            completion(.success([]))
            return
        }
        let group = DispatchGroup()
        var groupRooms: [ChatRoomItem] = []
        var directRooms: [ChatRoomItem] = []
        // 구독 중이면 Messages/{uid}가 이미 기기에 있으므로 REST로 상대를 열거하지 않고 바로 읽는다.
        let fetchDirectChatRooms = chatRoomListObservers.isEmpty ? ChatRemoteDataSource.fetchDirectChatRooms : ChatRemoteDataSource.fallbackFullRead

        group.enter()
        ChatRemoteDataSource.fetchGroupChatRooms(root: root, currentUid: currentUid) { rooms in
            groupRooms = rooms
            group.leave()
        }

        group.enter()
        ChatRemoteDataSource.fetchLastReadKeys(root: root, currentUid: currentUid) { lastReadKeys in
            fetchDirectChatRooms(root, currentUid, lastReadKeys) { rooms in
                ChatRemoteDataSource.fillMissingNames(root: root, rooms: rooms) { rooms in
                    directRooms = rooms
                    group.leave()
                }
            }
        }

        // 두 갈래 콜백 모두 정확히 한 번씩만 group.leave()를 호출하므로(각 하위 헬퍼가 성공/취소
        // 경로 모두에서 completion을 정확히 1회 호출하도록 짜여 있다) notify는 정확히 한 번만 실행된다.
        group.notify(queue: .main) {
            completion(.success(ChatRemoteDataSource.sortRooms(groupRooms + directRooms)))
        }
    }

    // 채팅 목록에 보이는 내용(새 메시지, 읽음 기록, 그룹 정보, 가입한 그룹)이 바뀔 때마다 onChange를 부른다. 구독을 시작한 직후에도 불린다.
    // fetchChatRooms가 읽는 곳을 그대로 구독하므로, 구독 중에 목록을 다시 읽으면 서버에 새로 요청하지 않고 받아 둔 데이터를 쓴다.
    // 읽지 못하는 곳이 있어도 목록 자체는 fetchChatRooms가 처리하므로 실패는 알리지 않는다
    func observeChatRooms(currentUid: String, onChange: @escaping () -> Void) {
        removeChatRoomsObserver()
        if let root = FirebaseRef.database(), !currentUid.isEmpty {
            let messagesReference = root.child("Messages")
            let groupListQuery = root.child("UserGroupList").child(currentUid).queryOrderedByValue().queryEqual(toValue: true)

            chatRoomListObservers = [messagesReference.child(currentUid), messagesReference.child("reads").child(currentUid)].map { reference in
                (reference, reference.observe(.value, with: { _ in onChange() }))
            }
            chatRoomListObservers.append((groupListQuery, groupListQuery.observe(.value, with: { [weak self] dataSnapshot in
                let groupKeys = Set(dataSnapshot.children.compactMap { ($0 as? DataSnapshot)?.key })

                self?.updateGroupChatRoomObservers(root: root, currentUid: currentUid, groupKeys: groupKeys, onChange: onChange)
                onChange()
            })))
        }
    }

    func removeChatRoomsObserver() {
        (chatRoomListObservers + groupChatRoomObservers.values.flatMap { $0 }).forEach { $0.query.removeObserver(withHandle: $0.handle) }
        chatRoomListObservers.removeAll()
        groupChatRoomObservers.removeAll()
    }

    // 새로 가입한 그룹은 구독하고 탈퇴한 그룹은 구독을 끊는다
    private func updateGroupChatRoomObservers(root: DatabaseReference, currentUid: String, groupKeys: Set<String>, onChange: @escaping () -> Void) {
        for groupKey in Set(groupChatRoomObservers.keys).subtracting(groupKeys) {
            groupChatRoomObservers.removeValue(forKey: groupKey)?.forEach { $0.query.removeObserver(withHandle: $0.handle) }
        }
        for groupKey in groupKeys where groupChatRoomObservers[groupKey] == nil {
            let queries: [DatabaseQuery] = [
                root.child("Messages").child(groupKey).queryOrderedByKey().queryLimited(toLast: ChatRemoteDataSource.unreadLimit),
                root.child("Groups").child(groupKey),
                root.child("Messages").child("reads").child(groupKey).child(currentUid)
            ]

            groupChatRoomObservers[groupKey] = queries.map { query in
                (query, query.observe(.value, with: { _ in onChange() }))
            }
        }
    }

    // 1:1 상대별로 내가 마지막으로 읽은 메시지 key. 읽지 못하면 nil을 넘기고, 이때는 안 읽은 메시지 수를 표시하지 않는다.
    private static func fetchLastReadKeys(root: DatabaseReference, currentUid: String, completion: @escaping ([String: String]?) -> Void) {
        root.child("Messages").child("reads").child(currentUid).observeSingleEvent(of: .value, with: { snapshot in
            var lastReadKeys: [String: String] = [:]

            for case let child as DataSnapshot in snapshot.children {
                lastReadKeys[child.key] = child.value as? String
            }
            completion(lastReadKeys)
        }, withCancel: { _ in completion(nil) })
    }

    private static func countUnread(_ messages: [DataSnapshot], currentUid: String, lastReadKeys: [String: String]?, room: String, joinTime: Int64 = 0) -> Int {
        if let lastReadKeys = lastReadKeys {
            return messages.compactMap(decode).filter {
                ReadStatus.isUnread(key: $0.key, from: $0.from, timestamp: $0.timestamp, uid: currentUid, joinTime: joinTime, lastReadKey: lastReadKeys[room])
            }.count
        } else {
            return 0
        }
    }

    // 최근 메시지가 전부 내가 보낸 것이라 이름을 못 찾은 방(title == uid)은 Users에서 이름을 읽어 채운다.
    private static func fillMissingNames(root: DatabaseReference, rooms: [ChatRoomItem], completion: @escaping ([ChatRoomItem]) -> Void) {
        let uids = rooms.filter { $0.title == $0.receiver }.map { $0.receiver }

        UserRemoteDataSource.fetchProfiles(uids: uids, root: root) { profiles in
            completion(rooms.map { room in
                ChatRoomItem(receiver: room.receiver, isGroupChat: room.isGroupChat, title: profiles[room.receiver]?.name ?? room.title,
                             imageURL: room.imageURL, preview: room.preview, timestamp: room.timestamp, unreadCount: room.unreadCount)
            })
        }
    }

    // UserGroupList/{uid}에서 value==true인 key들 → 각 key마다 Groups/{key}(이름·이미지)와
    // Messages/{key}의 최근 메시지(limitToLast(unreadLimit))를 순차 조회해 합친다. 순서는 입력 keys 순서를
    // 유지한다(fan-in 완료 순서가 아니라 dictionary에 key로 적재 후 keys 순회로 복원 — 정렬은
    // sortRooms가 최종적으로 다시 하므로 이 순서 자체는 결과에 영향 없다).
    private static func fetchGroupChatRooms(root: DatabaseReference,
                                             currentUid: String,
                                             completion: @escaping ([ChatRoomItem]) -> Void) {
        root.child("UserGroupList").child(currentUid).queryOrderedByValue().queryEqual(toValue: true)
            .observeSingleEvent(of: .value, with: { snapshot in
                var keys: [String] = []

                for case let child as DataSnapshot in snapshot.children {
                    keys.append(child.key)
                }
                guard !keys.isEmpty else {
                    completion([])
                    return
                }
                var rooms: [String: ChatRoomItem] = [:]
                var remaining = keys.count
                let finish = {
                    remaining -= 1
                    if remaining == 0 {
                        completion(keys.compactMap { rooms[$0] })
                    }
                }

                for key in keys {
                    ChatRemoteDataSource.fetchGroupRoom(root: root, currentUid: currentUid, key: key) { room in
                        rooms[key] = room
                        finish()
                    }
                }
            }, withCancel: { _ in completion([]) })
    }

    // 한 그룹 key에 대해 이름/이미지(Groups/{key})와 최근 메시지(Messages/{key} limitToLast(unreadLimit))를
    // 채운 ChatRoomItem 하나를 만든다. 메시지가 없으면 preview/timestamp가 nil이고, 폐쇄된 그룹이면 방 자체를 nil로 넘긴다. 모든 단계가 성공/취소 경로에서 정확히 한 번만 completion을
    // 부른다(그룹이나 메시지 조회에 실패한 방도 nil, 읽음 기록만 실패하면 안 읽은 수 0).
    private static func fetchGroupRoom(root: DatabaseReference, currentUid: String, key: String, completion: @escaping (ChatRoomItem?) -> Void) {
        root.child("Messages").child(key).queryOrderedByKey().queryLimited(toLast: unreadLimit).observeSingleEvent(of: .value, with: { messagesSnapshot in
            let messages = messagesSnapshot.children.compactMap { $0 as? DataSnapshot }
            let lastMessage = messages.last
            let preview = lastMessage?.childSnapshot(forPath: "message").value as? String
            let timestamp = (lastMessage?.childSnapshot(forPath: "timestamp").value as? NSNumber)?.int64Value

            root.child("Groups").child(key).observeSingleEvent(of: .value, with: { groupSnapshot in
                let image = groupSnapshot.childSnapshot(forPath: "image").value as? String

                if let name = groupSnapshot.childSnapshot(forPath: "name").value as? String {
                    let joinTime = (groupSnapshot.childSnapshot(forPath: "joinTimes/\(currentUid)").value as? NSNumber)?.int64Value ?? 0
                    var room = ChatRoomItem(receiver: key, isGroupChat: true, title: name, imageURL: image, preview: preview, timestamp: timestamp)

                    root.child("Messages").child("reads").child(key).child(currentUid).observeSingleEvent(of: .value, with: { readSnapshot in
                        let lastReadKeys = (readSnapshot.value as? String).map { [key: $0] } ?? [:]

                        room.unreadCount = countUnread(messages, currentUid: currentUid, lastReadKeys: lastReadKeys, room: key, joinTime: joinTime)
                        completion(room)
                    }, withCancel: { _ in
                        completion(room)
                    })
                } else {
                    completion(nil)
                }
            }, withCancel: { _ in
                completion(nil)
            })
        }, withCancel: { _ in
            completion(nil)
        })
    }

    // Task 12(3차) — ① REST shallow(?shallow=true)로 Messages/{uid}의 자식 key(=상대 uid)만 얕게
    // 열거한다(Firebase iOS SDK에 얕은 조회 API가 없어 URLSession 직접 호출). 기존처럼 전체 스레드를
    // 한 번에 내려받지 않으므로 대화 상대가 많고 스레드가 길수록 절감 폭이 크다(스펙 §3.6 개선).
    // ② 얕은 열거로 얻은 상대 uid마다 Messages/{uid}/{상대}를 queryLimited(toLast: unreadLimit)으로 개별
    // 조회해 마지막 메시지 preview/timestamp와, 역순으로 from != uid인 첫 메시지의 name을
    // 뽑는다(fallbackFullRead와 동일 로직 범위, fan-in은 fetchGroupChatRooms와 동일한 remaining
    // 카운터 관례). REST 열기 자체가 실패(규칙 거부·비2xx·네트워크 오류·비JSON 등)하면 기능 무손실로
    // fallbackFullRead(아래, 구 fetchDirectChatRooms 본문)로 강등한다.
    //
    // Firebase 세션이 있으면 ID 토큰을 얻어 REST 요청에 `&auth=`로 실어 보낸다. 세션이 없으면 토큰 없이
    // 시도하고, 아래 performShallowFetch의 상태코드/`error` 필드 검사로 거부되면 fallbackFullRead로 강등한다.
    private static func fetchDirectChatRooms(root: DatabaseReference,
                                              currentUid: String,
                                              lastReadKeys: [String: String]?,
                                              completion: @escaping ([ChatRoomItem]) -> Void) {
        // DatabaseReference.url(Firebase iOS SDK) — root(루트 DatabaseReference)가 가리키는 위치의
        // 데이터베이스 URL 문자열. root는 항상 루트 ref로 호출되므로 이 값이 곧 DB 루트 URL이다.
        // fix round 1(Finding 2) — 트레일링 슬래시가 붙어 오면 "//Messages" 이중 슬래시로 URL이
        // 깨질 수 있어 정규화한다.
        let databaseURL = root.url.hasSuffix("/") ? String(root.url.dropLast()) : root.url

        if let user = Auth.auth().currentUser {
            user.getIDToken { token, error in
                guard let token = token, error == nil else {
                    // 토큰 조회 자체가 실패 — REST를 시도하지 않고 바로 폴백(기능 무손실).
                    fallbackFullRead(root: root, currentUid: currentUid, lastReadKeys: lastReadKeys, completion: completion)
                    return
                }
                ChatRemoteDataSource.performShallowFetch(databaseURL: databaseURL, root: root, currentUid: currentUid, lastReadKeys: lastReadKeys,
                                                          authToken: token, completion: completion)
            }
        } else {
            ChatRemoteDataSource.performShallowFetch(databaseURL: databaseURL, root: root, currentUid: currentUid, lastReadKeys: lastReadKeys, authToken: nil, completion: completion)
        }
    }

    // ①의 실제 REST 호출 + 상태 판정 + ②의 상대별 SDK fan-in. authToken이 있으면 `?shallow=true&auth=`
    // 형태로 붙인다(먼저 붙는 shallow=true가 이미 '?'를 쓰므로 auth는 항상 '&'로 연결).
    private static func performShallowFetch(databaseURL: String,
                                             root: DatabaseReference,
                                             currentUid: String,
                                             lastReadKeys: [String: String]?,
                                             authToken: String?,
                                             completion: @escaping ([ChatRoomItem]) -> Void) {
        var urlString = "\(databaseURL)/Messages/\(currentUid).json?shallow=true"

        if let authToken = authToken {
            urlString += "&auth=\(authToken)"
        }
        guard let url = URL(string: urlString) else {
            fallbackFullRead(root: root, currentUid: currentUid, lastReadKeys: lastReadKeys, completion: completion)
            return
        }
        URLSession.shared.dataTask(with: url) { data, response, error in
            // URLSession 콜백은 백그라운드 큐에서 오므로 이후 Firebase SDK 호출/completion을 메인
            // 스레드로 명시 디스패치한다(Firebase 콜백 자체는 메인 큐 관례이므로 여기서 한 번만).
            DispatchQueue.main.async {
                // fix round 1(Finding 1) — RTDB REST는 규칙 거부 시에도 HTTP 401(또는 4xx) +
                // {"error":"Permission denied"}라는 "정상 JSON"을 돌려준다. error(전송 계층 오류)만
                // 보면 이 케이스를 못 걸러 otherUids가 ["error"] 하나로 오탐되어 DM 목록이 통째로
                // 사라진다 — 상태코드 200과 "error" 키 부재를 함께 확인해야 진짜 성공이다.
                guard error == nil,
                      let http = response as? HTTPURLResponse, http.statusCode == 200,
                      let data = data,
                      let keys = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      keys["error"] == nil else {
                    fallbackFullRead(root: root, currentUid: currentUid, lastReadKeys: lastReadKeys, completion: completion)   // 규칙 거부·비2xx·비JSON 등 — 현행 전체 조회로 강등(기능 무손실)
                    return
                }
                guard !keys.isEmpty else {
                    completion([])
                    return
                }
                let otherUids = Array(keys.keys)
                var rooms: [String: ChatRoomItem] = [:]
                var remaining = otherUids.count
                let finish = {
                    remaining -= 1
                    if remaining == 0 {
                        completion(otherUids.compactMap { rooms[$0] })
                    }
                }

                for otherUid in otherUids {
                    root.child("Messages").child(currentUid).child(otherUid)
                        .queryOrderedByKey().queryLimited(toLast: ChatRemoteDataSource.unreadLimit)
                        .observeSingleEvent(of: .value, with: { snapshot in
                            var messages: [DataSnapshot] = []

                            for case let messageSnapshot as DataSnapshot in snapshot.children {
                                messages.append(messageSnapshot)
                            }
                            guard let lastMessage = messages.last else {
                                finish()
                                return
                            }
                            let preview = lastMessage.childSnapshot(forPath: "message").value as? String
                            let timestamp = (lastMessage.childSnapshot(forPath: "timestamp").value as? NSNumber)?.int64Value

                            // 조회한 범위 안을 역순 탐색해 from != currentUid(상대가 보낸)인 첫 메시지의 name을 상대
                            // 이름으로 삼는다 — 없으면(전부 내가 보낸 메시지) uid로 강등.
                            var title = otherUid

                            for index in stride(from: messages.count - 1, through: 0, by: -1) {
                                guard let from = messages[index].childSnapshot(forPath: "from").value as? String, from != currentUid else {
                                    continue
                                }
                                title = messages[index].childSnapshot(forPath: "name").value as? String ?? otherUid
                                break
                            }
                            rooms[otherUid] = ChatRoomItem(receiver: otherUid, isGroupChat: false, title: title,
                                                            imageURL: EndPoint.userImage(uid: otherUid), preview: preview, timestamp: timestamp,
                                                            unreadCount: ChatRemoteDataSource.countUnread(messages, currentUid: currentUid, lastReadKeys: lastReadKeys, room: otherUid))
                            finish()
                        }, withCancel: { _ in
                            finish()
                        })
                }
            }
        }.resume()
    }

    // 구 fetchDirectChatRooms 본문(이름만 변경, Task 12) — Messages/{uid} 전체를 1회 조회. 자식
    // (key=상대 uid) 하나가 스레드 하나다. 이미 전체가 메모리에 있으므로 스레드마다 추가 네트워크
    // 조회 없이 로컬에서만 마지막 메시지/상대 이름을 뽑는다. 자식 순서는 Firebase 기본 정렬(명시
    // orderBy가 없으면 key 오름차순)에 의존한다. REST shallow 열거가 실패했을 때의 기능 무손실
    // 폴백으로 쓰인다(위 fetchDirectChatRooms 참고) — 결과는 항상 완전하다.
    private static func fallbackFullRead(root: DatabaseReference,
                                          currentUid: String,
                                          lastReadKeys: [String: String]?,
                                          completion: @escaping ([ChatRoomItem]) -> Void) {
        root.child("Messages").child(currentUid).observeSingleEvent(of: .value, with: { snapshot in
            var rooms: [ChatRoomItem] = []

            for case let threadSnapshot as DataSnapshot in snapshot.children {
                let otherUid = threadSnapshot.key
                var messages: [DataSnapshot] = []

                for case let messageSnapshot as DataSnapshot in threadSnapshot.children {
                    messages.append(messageSnapshot)
                }
                guard let lastMessage = messages.last else {
                    continue
                }
                let preview = lastMessage.childSnapshot(forPath: "message").value as? String
                let timestamp = (lastMessage.childSnapshot(forPath: "timestamp").value as? NSNumber)?.int64Value

                // 뒤에서부터 최대 10건만 역순 탐색해 from != currentUid(상대가 보낸)인 첫 메시지의
                // name을 상대 이름으로 삼는다 — 없으면(최근 10건이 전부 내가 보낸 메시지) uid로 강등.
                var title = otherUid
                let floor = max(0, messages.count - 10)

                for index in stride(from: messages.count - 1, through: floor, by: -1) {
                    guard let from = messages[index].childSnapshot(forPath: "from").value as? String, from != currentUid else {
                        continue
                    }
                    title = messages[index].childSnapshot(forPath: "name").value as? String ?? otherUid
                    break
                }
                rooms.append(ChatRoomItem(receiver: otherUid, isGroupChat: false, title: title,
                                           imageURL: EndPoint.userImage(uid: otherUid), preview: preview, timestamp: timestamp,
                                           unreadCount: ChatRemoteDataSource.countUnread(messages, currentUid: currentUid, lastReadKeys: lastReadKeys, room: otherUid)))
            }
            completion(rooms)
        }, withCancel: { _ in completion([]) })
    }

    // 정렬: timestamp 내림차순, nil(아직 메시지가 없는 그룹채팅방)은 뒤로 보내되 이름 오름차순(스펙 §3.6).
    // 동일 timestamp를 가진 항목끼리도 이름 오름차순으로 묶어 정렬 결과가 매 호출 안정적이게 한다.
    private static func sortRooms(_ rooms: [ChatRoomItem]) -> [ChatRoomItem] {
        rooms.sorted { lhs, rhs in
            switch (lhs.timestamp, rhs.timestamp) {
            case let (l?, r?):
                return l != r ? l > r : lhs.title < rhs.title
            case (nil, nil):
                return lhs.title < rhs.title
            case (nil, _):
                return false
            case (_, nil):
                return true
            }
        }
    }

    // MARK: - 경로 헬퍼 + 디코드

    private func threadRef(currentUid: String, receiver: String, isGroupChat: Bool) -> DatabaseReference? {
        guard let root = FirebaseRef.database() else { return nil }
        let messages = root.child("Messages")
        return isGroupChat ? messages.child(receiver) : messages.child(currentUid).child(receiver)
    }

    private static func decode(_ snapshot: DataSnapshot) -> MessageItem? {
        return (snapshot.value as? [String: Any]).flatMap { decode(key: snapshot.key, $0) }
    }

    private static func decode(key: String, _ dict: [String: Any]) -> MessageItem? {
        guard let from = dict["from"] as? String,
              let message = dict["message"] as? String else {
            return nil
        }
        return MessageItem(key: key,
                           from: from,
                           name: dict["name"] as? String ?? "",
                           message: message,
                           type: dict["type"] as? String ?? "text",
                           seen: (dict["seen"] as? Bool) ?? (dict["seen"] as? NSNumber)?.boolValue ?? false,
                           timestamp: (dict["timestamp"] as? NSNumber)?.int64Value ?? 0,
                           image: dict["image"] as? String,
                           fileUrl: dict["fileUrl"] as? String,
                           fileName: dict["fileName"] as? String,
                           fileSize: (dict["fileSize"] as? NSNumber)?.int64Value ?? 0)
    }
}
