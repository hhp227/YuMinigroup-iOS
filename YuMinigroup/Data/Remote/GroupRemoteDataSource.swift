//
//  GroupRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.GroupRemoteDataSource 대응.
//
//  LMS 서버가 닫혀 멤버 목록(fetchMembers)을 뺀 모든 기능을 Android와 동일하게 Firebase로만 처리한다.
//   - Groups/{key}                  : 그룹 정보 + members({uid: true=가입, false=승인 대기}) + memberCount
//   - UserGroupList/{uid}/{key}     : 내 그룹 목록(값의 의미는 members와 같다)
//   - GroupJoinTimes/{key}/{uid}    : 가입(승인 대기 중이면 신청) 시각
//
//  Android는 그룹을 하나 읽을 때마다 onSuccess를 부르지만, 여기서는 모두 읽은 뒤 completion을 한 번만 부른다.
//

import Foundation
import UIKit
import FirebaseAuth
import FirebaseDatabase
import FirebaseStorage

final class GroupRemoteDataSource {
    // Android mLastKey/mStopRequestMore 대응 — 그룹찾기 페이징 상태. resetGroupPaging()으로 되돌린다.
    private var lastKey: String?
    private var stopRequestMore = false

    // MARK: - 가입한 그룹 / 가입신청중 그룹 목록 (GroupMainView, RequestView)

    func fetchJoinedGroups(completion: @escaping (Resource<[GroupItem]>) -> Void) {
        GroupRemoteDataSource.fetchMyGroups(isApproved: true, completion: completion)
    }

    func fetchJoinRequestGroups(completion: @escaping (Resource<[GroupItem]>) -> Void) {
        GroupRemoteDataSource.fetchMyGroups(isApproved: false, completion: completion)
    }

    private static func fetchMyGroups(isApproved: Bool, completion: @escaping (Resource<[GroupItem]>) -> Void) {
        completion(.loading)
        guard let uid = PreferenceManager.shared.user?.uid, let root = FirebaseRef.database() else {
            completion(.error(GroupRemoteDataSource.groupListFailureMessage))
            return
        }
        let query = root.child("UserGroupList").child(uid).queryOrderedByValue().queryEqual(toValue: isApproved)

        query.observeSingleEvent(of: .value, with: { snapshot in
            let keys = snapshot.children.compactMap { ($0 as? DataSnapshot)?.key }

            GroupRemoteDataSource.fetchGroups(keys: keys, uid: uid, groupsRef: root.child("Groups"), completion: completion)
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // Android fetchDataTaskFromFirebase 대응 — 응답 도착 순서와 무관하게 keys 순서를 유지한다.
    // 이미 삭제된 그룹(노드 없음)은 건너뛰고, 하나도 읽지 못했을 때만 오류로 처리한다.
    private static func fetchGroups(keys: [String],
                                    uid: String,
                                    groupsRef: DatabaseReference,
                                    completion: @escaping (Resource<[GroupItem]>) -> Void) {
        guard !keys.isEmpty else {
            completion(.success([]))
            return
        }
        var groups: [String: GroupItem] = [:]
        var lastError: Error?
        var remaining = keys.count
        let finish: () -> Void = {
            remaining -= 1
            guard remaining == 0 else {
                return
            }
            if groups.isEmpty, let error = lastError {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(keys.compactMap { groups[$0] }))
            }
        }

        for key in keys {
            groupsRef.child(key).observeSingleEvent(of: .value, with: { snapshot in
                groups[key] = GroupRemoteDataSource.groupItem(from: snapshot, uid: uid)
                finish()
            }, withCancel: { error in
                lastError = error
                finish()
            })
        }
    }

    // Groups/{key} → GroupItem. isAdmin은 사용자마다 다른 값이라 저장된 "admin" 필드를 쓰지 않고
    // Android와 동일하게 그룹을 만든 사람(authorUid)인지로 채운다.
    private static func groupItem(from snapshot: DataSnapshot, uid: String) -> GroupItem? {
        guard let value = snapshot.value as? [String: Any] else {
            return nil
        }
        let authorUid = value["authorUid"] as? String
        let members = GroupRemoteDataSource.members(of: value)
        let timestamp = (value["timestamp"] as? NSNumber)?.doubleValue

        return GroupItem(
            id: value["id"] as? String ?? snapshot.key,
            key: snapshot.key,
            name: value["name"] as? String ?? "",
            image: value["image"] as? String ?? "",
            info: value["info"] as? String,
            description_: value["description"] as? String,
            joinType: value["joinType"] as? String,
            isAdmin: authorUid == uid,
            author: value["author"] as? String,
            authorUid: authorUid,
            memberCount: (value["memberCount"] as? NSNumber)?.intValue ?? members?.count ?? 0,
            timestamp: timestamp.map { Date(timeIntervalSince1970: $0 / 1000) },
            members: members
        )
    }

    // MARK: - 그룹찾기 목록 (FindGroupView)

    private static let groupListFailureMessage = "그룹 목록을 불러오지 못했습니다."

    // Android isStopRequestMore() 대응.
    var isGroupPagingStopped: Bool {
        stopRequestMore
    }

    // Android setLastKey(null) 대응 — 새로고침 시 커서와 끝 표시를 함께 되돌린다.
    func resetGroupPaging() {
        lastKey = nil
        stopRequestMore = false
    }

    // Android getNotJoinedGroupList 대응 — 이미 가입한 그룹(members 값이 true)만 뺀다. 승인 대기(false)인
    // 그룹은 신청을 취소할 수 있도록 남긴다.
    func fetchNotJoinedGroups(limit: Int, completion: @escaping (Resource<[GroupItem]>) -> Void) {
        completion(.loading)
        guard let uid = PreferenceManager.shared.user?.uid, let root = FirebaseRef.database() else {
            completion(.error(GroupRemoteDataSource.groupListFailureMessage))
            return
        }
        fetchNotJoinedGroupPage(uid: uid, groupsRef: root.child("Groups"), limit: limit, completion: completion)
    }

    // 한 페이지가 모두 가입한 그룹이면 보여줄 그룹이 나오거나 끝에 닿을 때까지 다음 페이지를 이어서 읽는다.
    private func fetchNotJoinedGroupPage(uid: String,
                                         groupsRef: DatabaseReference,
                                         limit: Int,
                                         completion: @escaping (Resource<[GroupItem]>) -> Void) {
        var query = groupsRef.queryOrderedByKey()

        if let lastKey = lastKey {
            query = query.queryStarting(afterValue: lastKey)
        }
        query.queryLimited(toFirst: UInt(limit)).observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else {
                return
            }
            let children = snapshot.children.compactMap { $0 as? DataSnapshot }
            let groups = children
                .compactMap { GroupRemoteDataSource.groupItem(from: $0, uid: uid) }
                .filter { $0.members?[uid] != true }

            if let last = children.last {
                self.lastKey = last.key
            }
            self.stopRequestMore = children.count < limit
            if groups.isEmpty && !self.stopRequestMore {
                self.fetchNotJoinedGroupPage(uid: uid, groupsRef: groupsRef, limit: limit, completion: completion)
            } else {
                completion(.success(groups))
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // MARK: - 그룹 멤버 목록 (Task 14: Tab3View)

    // Android는 이 요청만 유일하게 Repository/DataSource 계층 없이 viewmodel.Tab3ViewModel.fetchMemberList(offset)이
    // 직접 Volley StringRequest(GET, EndPoint.MEMBER_LIST + "?CLUB_GRP_ID=..&startM=..&displayM=40")를 쏜다
    // (1차분 GroupRemoteDataSource.java에는 멤버 목록 코드가 아예 없다 — Tab3ViewModel.java에서 직접 확인했다).
    // 이 포팅은 브리프가 지시한 DataSource→Repository→ViewModel 계층 구조를 지켜 여기로 옮기되, 요청 방식은
    // Android 그대로 GET+쿼리스트링을 쓴다(리뷰 조정: 이 태스크 브리프는 GET→POST 전환을 승인하지 않았고,
    // share_member_list.acl 엔드포인트를 여기서 직접 검증할 수 없어 POST 수용 여부를 확인할 방법이 없다 —
    // 이 코드베이스에 이미 GET+쿼리스트링 전례가 있다: UserRemoteDataSource.swift의 myInfo/getUserImage
    // 요청이 같은 패턴이다). 파라미터 이름(CLUB_GRP_ID/startM/displayM)과 페이지 크기(LIMIT=40)는 Android
    // Tab3ViewModel.java 그대로. groupId는 숫자형이 보통이지만 방어적으로 쿼리 퍼센트 인코딩을 거친다.
    func fetchMembers(groupId: String, offset: Int, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        completion(.loading)
        let cookie = CookieStore.shared.cookieHeader ?? ""
        let encodedGroupId = groupId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? groupId
        let url = "\(EndPoint.memberList)?CLUB_GRP_ID=\(encodedGroupId)&startM=\(offset)&displayM=40"

        HttpClient.request(url, method: "GET", headers: ["Cookie": cookie]) { result in
            switch result {
            case .failure(let error):
                completion(.error(error.localizedDescription))
            case .success(let html):
                completion(.success(GroupRemoteDataSource.parseMembers(from: html)))
            }
        }
    }

    // MARK: - 그룹 설정 (Task 7: 3차 데이터층, SettingsView/DefaultSettingView)

    // Android getGroup 대응 — LMS 서버가 닫혀 수정 폼을 긁어올 수 없으므로 Groups/{key}를 그대로 읽는다.
    func fetchGroupSetting(key: String?, completion: @escaping (Resource<(name: String, description: String, joinType: String)>) -> Void) {
        completion(.loading)
        guard let groupRef = GroupRemoteDataSource.groupReference(key: key) else {
            completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
            return
        }
        groupRef.observeSingleEvent(of: .value, with: { snapshot in
            guard let group = snapshot.value as? [String: Any], let name = group["name"] as? String else {
                completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
                return
            }
            completion(.success((name: name,
                                 description: group["description"] as? String ?? "",
                                 joinType: group["joinType"] as? String ?? "0")))
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // Android setGroup 대응 — 커버를 새로 골랐으면 Storage에 올린 뒤 그 URL까지 함께 Groups/{key}에 반영한다.
    // 새 커버가 없으면 imageURL은 nil이고 기존 이미지를 유지한다.
    func updateGroup(key: String?,
                     title: String,
                     description: String,
                     joinType: String,
                     image: UIImage?,
                     completion: @escaping (Resource<(name: String, description: String, joinType: String, imageURL: String?)>) -> Void) {
        completion(.loading)
        guard let groupRef = GroupRemoteDataSource.groupReference(key: key) else {
            completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
            return
        }
        guard let image = image else {
            GroupRemoteDataSource.updateGroupInFirebase(groupRef: groupRef, name: title, description: description, joinType: joinType, imageURL: nil, completion: completion)
            return
        }
        GroupRemoteDataSource.uploadGroupImage(image) { result in
            switch result {
            case .success(let imageURL):
                GroupRemoteDataSource.updateGroupInFirebase(groupRef: groupRef, name: title, description: description, joinType: joinType, imageURL: imageURL, completion: completion)
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }

    private static let groupNotFoundMessage = "그룹 정보를 찾을 수 없습니다."

    private static func groupReference(key: String?) -> DatabaseReference? {
        guard let key = key, !key.isEmpty else {
            return nil
        }
        return FirebaseRef.database()?.child("Groups").child(key)
    }

    // Android updateGroupDataToFirebase 대응 — 노드 전체를 덮어쓰지 않고 바뀐 필드만 갱신해, 그 사이 일어난
    // 다른 사용자의 가입/탈퇴(members)를 지우지 않는다. 커버는 매번 새 파일로 올라가므로 교체가 반영된 뒤에
    // 이전 파일을 지운다.
    private static func updateGroupInFirebase(groupRef: DatabaseReference,
                                              name: String,
                                              description: String,
                                              joinType: String,
                                              imageURL: String?,
                                              completion: @escaping (Resource<(name: String, description: String, joinType: String, imageURL: String?)>) -> Void) {
        groupRef.observeSingleEvent(of: .value, with: { snapshot in
            guard snapshot.exists() else {
                StorageCleaner.delete(imageURL) // 붙일 그룹이 없으니 방금 올린 파일도 남기지 않는다
                completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
                return
            }
            let oldImageURL = snapshot.childSnapshot(forPath: "image").value as? String
            var updates: [String: Any] = [
                "name": name,
                "description": description,
                "joinType": joinType
            ]

            if let imageURL = imageURL {
                updates["image"] = imageURL
            }
            groupRef.updateChildValues(updates) { error, _ in
                if let error = error {
                    StorageCleaner.delete(imageURL)
                    completion(.error(error.localizedDescription))
                    return
                }
                if imageURL != nil, oldImageURL != imageURL {
                    StorageCleaner.delete(oldImageURL)
                }
                completion(.success((name: name, description: description, joinType: joinType, imageURL: imageURL)))
            }
        }, withCancel: { error in
            StorageCleaner.delete(imageURL)
            completion(.error(error.localizedDescription))
        })
    }

    // MARK: - 가입신청/신청취소/탈퇴 (GroupInfoDialogView, Tab4View)

    // Android GroupInfoViewModel.insertGroupToFirebase 대응. 가입 방식은 목록을 띄운 뒤 바뀌었을 수 있으므로
    // 트랜잭션이 읽은 그룹의 현재 값을 쓴다: "0"(자동 승인) → 바로 가입, 그 외 → 승인 대기.
    func registerGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        completion(.loading)
        guard let key = key,
              let groupRef = GroupRemoteDataSource.groupReference(key: key),
              let uid = PreferenceManager.shared.user?.uid,
              let root = FirebaseRef.database() else {
            completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
            return
        }
        GroupRemoteDataSource.updateMembers(groupRef: groupRef, mutate: { members, joinType in
            // 그 사이 승인되었다면 가입 상태를 승인 대기로 되돌리지 않는다
            if members[uid] != true {
                members[uid] = joinType == "0"
            }
        }, completion: { result in
            switch result {
            case .failure(let error):
                completion(.error(error.localizedDescription))
            case .success(let members):
                guard let isApproved = members?[uid] else {
                    completion(.error(GroupRemoteDataSource.groupNotFoundMessage)) // 이미 폐쇄된 그룹
                    return
                }
                GroupRemoteDataSource.commit([
                    "UserGroupList/\(uid)/\(key)": isApproved,
                    "GroupJoinTimes/\(key)/\(uid)": ServerValue.timestamp()
                ], root: root, completion: completion)
            }
        })
    }

    // Android GroupInfoViewModel.deleteUserInGroupFromFirebase 대응.
    func cancelJoinRequest(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        GroupRemoteDataSource.removeMembership(key: key, completion: completion)
    }

    // Android removeGroup(isAdmin=false) 대응.
    func leaveGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        GroupRemoteDataSource.removeMembership(key: key, completion: completion)
    }

    // 신청취소와 탈퇴는 지우는 기록이 같다. 그룹이 이미 폐쇄되었더라도 내 목록에 남은 기록은 정리한다.
    private static func removeMembership(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        completion(.loading)
        guard let key = key,
              let groupRef = groupReference(key: key),
              let uid = PreferenceManager.shared.user?.uid,
              let root = FirebaseRef.database() else {
            completion(.error(groupNotFoundMessage))
            return
        }
        updateMembers(groupRef: groupRef, mutate: { members, _ in
            members.removeValue(forKey: uid)
        }, completion: { result in
            switch result {
            case .failure(let error):
                completion(.error(error.localizedDescription))
            case .success:
                commit([
                    "UserGroupList/\(uid)/\(key)": NSNull(),
                    "GroupJoinTimes/\(key)/\(uid)": NSNull()
                ], root: root, completion: completion)
            }
        })
    }

    // Android는 Groups/{key}를 읽어 통째로 다시 쓰므로 두 사람이 동시에 가입/탈퇴하면 한쪽 변경이 사라진다.
    // 여기서는 트랜잭션으로 members/memberCount를 갱신한다. 그룹이 없으면 만들지 않고 nil을 돌려준다.
    private static func updateMembers(groupRef: DatabaseReference,
                                      mutate: @escaping (_ members: inout [String: Bool], _ joinType: String?) -> Void,
                                      completion: @escaping (Result<[String: Bool]?, Error>) -> Void) {
        groupRef.runTransactionBlock({ currentData in
            // 로컬 캐시가 없으면 처음엔 nil로 불린다 — 그대로 돌려주면 서버 값으로 다시 불린다
            guard var group = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }
            var members = GroupRemoteDataSource.members(of: group) ?? [:]

            mutate(&members, group["joinType"] as? String)
            group["members"] = members
            group["memberCount"] = members.count
            currentData.value = group
            return TransactionResult.success(withValue: currentData)
        }, andCompletionBlock: { error, _, snapshot in
            if let error = error {
                completion(.failure(error))
                return
            }
            completion(.success((snapshot?.value as? [String: Any]).map { GroupRemoteDataSource.members(of: $0) ?? [:] }))
        })
    }

    private static func members(of group: [String: Any]) -> [String: Bool]? {
        (group["members"] as? [String: Any])?.compactMapValues { $0 as? Bool }
    }

    private static func commit(_ updates: [String: Any], root: DatabaseReference, completion: @escaping (Resource<Bool>) -> Void) {
        root.updateChildValues(updates) { error, _ in
            if let error = error {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(true))
            }
        }
    }

    // MARK: - 그룹 생성 (Task 5: 2차 데이터층, CreateGroupView)

    // Android addGroup 대응 — LMS 서버가 닫혀 Firebase만 쓴다. 커버가 있으면 Storage에 먼저 올리고,
    // 그 다운로드 URL을 담아 그룹을 기록한다.
    func addGroup(title: String,
                  description: String,
                  joinType: String,
                  image: UIImage?,
                  completion: @escaping (Resource<(key: String?, group: GroupItem)>) -> Void) {
        completion(.loading)
        guard let image = image else {
            GroupRemoteDataSource.insertGroupToFirebase(groupName: title, description: description, joinType: joinType, imageURL: nil, completion: completion)
            return
        }
        GroupRemoteDataSource.uploadGroupImage(image) { result in
            switch result {
            case .success(let imageURL):
                GroupRemoteDataSource.insertGroupToFirebase(groupName: title, description: description, joinType: joinType, imageURL: imageURL, completion: completion)
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }

    // Android uploadGroupImage 대응 — 그룹 생성과 그룹 설정이 함께 쓰는 커버 업로드. 성공하면 다운로드 URL을 넘긴다.
    // Storage 규칙이 로그인한 사용자만 쓰기를 허용하므로 Firebase 세션이 없으면 올리기 전에 알린다.
    private static func uploadGroupImage(_ image: UIImage, completion: @escaping (Result<String, Error>) -> Void) {
        guard FirebaseRef.isConfigured, Auth.auth().currentUser != nil else {
            completion(.failure(AppError(message: "이미지를 올리려면 Firebase 로그인이 필요합니다. 다시 로그인해주세요.")))
            return
        }
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            completion(.failure(AppError(message: "이미지를 변환하지 못했습니다.")))
            return
        }
        let fileName = UUID().uuidString.replacingOccurrences(of: "-", with: "") + ".jpg"
        let storageReference = Storage.storage().reference(withPath: "group_images").child(fileName)
        let metadata = StorageMetadata()

        metadata.contentType = "image/jpeg"
        storageReference.putData(imageData, metadata: metadata) { _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            storageReference.downloadURL { url, error in
                if let url = url {
                    completion(.success(url.absoluteString))
                } else {
                    completion(.failure(error ?? AppError(message: "이미지 업로드에 실패했습니다.")))
                }
            }
        }
    }

    // Android insertGroupToFirebase 대응 — Groups/{key}·UserGroupList/{uid}/{key}·GroupJoinTimes/{key}/{uid}를
    // updateChildValues 하나로 원자 기록한다. LMS 그룹 번호가 없으므로 Android와 같이 push key를 id로도 쓴다.
    private static func insertGroupToFirebase(groupName: String,
                                              description: String,
                                              joinType: String,
                                              imageURL: String?,
                                              completion: @escaping (Resource<(key: String?, group: GroupItem)>) -> Void) {
        guard let root = FirebaseRef.database(),
              let user = PreferenceManager.shared.user,
              let uid = user.uid,
              let key = root.childByAutoId().key else {
            StorageCleaner.delete(imageURL)
            completion(.error("그룹 생성에 실패했습니다."))
            return
        }
        let now = Date()
        // 필드명은 Android Bean 직렬화와 동일하게 — "admin"은 Android가 항상 false로 내려보내는 필드다.
        var groupDict: [String: Any] = [
            "admin": false,
            "id": key,
            "timestamp": Int64(now.timeIntervalSince1970 * 1000),
            "author": user.name ?? "",
            "authorUid": uid,
            "name": groupName,
            "description": description,
            "joinType": joinType,
            "members": [uid: true],
            "memberCount": 1
        ]

        // 커버가 없으면 필드를 비워 두고 표시 단계의 placeholder에 맡긴다(Android와 동일).
        if let imageURL = imageURL {
            groupDict["image"] = imageURL
        }
        let updates: [String: Any] = [
            "Groups/\(key)": groupDict,
            "UserGroupList/\(uid)/\(key)": true,
            "GroupJoinTimes/\(key)/\(uid)": ServerValue.timestamp()
        ]

        root.updateChildValues(updates) { error, _ in
            if let error = error {
                StorageCleaner.delete(imageURL)
                completion(.error(error.localizedDescription))
                return
            }
            let group = GroupItem(
                id: key,
                key: key,
                name: groupName,
                image: imageURL ?? "",
                info: nil,
                description_: description,
                joinType: joinType,
                isAdmin: true,
                author: user.name ?? "",
                authorUid: uid,
                memberCount: 1,
                timestamp: now,
                members: [uid: true]
            )

            completion(.success((key: key, group: group)))
        }
    }

    // MARK: - 폐쇄 (Tab4View)

    // Android removeGroup(isAdmin=true) 대응 — 멤버 전원의 목록 항목, 게시글, 댓글, 가입 시각, 그룹을 한 번에
    // 지운 뒤, 참조를 잃은 이미지를 정리한다.
    func deleteGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        completion(.loading)
        guard let key = key,
              let groupRef = GroupRemoteDataSource.groupReference(key: key),
              let uid = PreferenceManager.shared.user?.uid,
              let root = FirebaseRef.database() else {
            completion(.error(GroupRemoteDataSource.groupNotFoundMessage))
            return
        }
        let cancel: (Error) -> Void = { completion(.error($0.localizedDescription)) }

        groupRef.observeSingleEvent(of: .value, with: { groupSnapshot in
            root.child("Articles").child(key).observeSingleEvent(of: .value, with: { articlesSnapshot in
                var imageURLs = [groupSnapshot.childSnapshot(forPath: "image").value as? String]
                var updates: [String: Any] = [
                    "Groups/\(key)": NSNull(),
                    "Articles/\(key)": NSNull(),
                    "GroupJoinTimes/\(key)": NSNull(),
                    "UserGroupList/\(uid)/\(key)": NSNull()
                ]

                for case let member as DataSnapshot in groupSnapshot.childSnapshot(forPath: "members").children {
                    updates["UserGroupList/\(member.key)/\(key)"] = NSNull()
                }
                for case let article as DataSnapshot in articlesSnapshot.children {
                    updates["Replys/\(article.key)"] = NSNull()
                    imageURLs += article.childSnapshot(forPath: "images").children.map { ($0 as? DataSnapshot)?.value as? String }
                }
                GroupRemoteDataSource.commit(updates, root: root) { resource in
                    if case .success = resource {
                        imageURLs.forEach { StorageCleaner.delete($0) }
                    }
                    completion(resource)
                }
            }, withCancel: cancel)
        }, withCancel: cancel)
    }

    // MARK: - 멤버 목록 HTML 파싱 (Android Tab3ViewModel.fetchMemberList try 블록 대응)

    // Android는 id="member_list" 컨테이너 안에서 서로 다른 3개 셀렉터로 각각 배열을 얻은 뒤(체크박스
    // input[name=memberIdCheck], img[title=프로필], 컨테이너 전체의 모든 span) "같은 인덱스 = 같은 멤버 행"
    // 이라고 가정하고 zip한다(getAllElements(name, "memberIdCheck", false) / getAllElements(title, "프로필",
    // false) / getAllElements(HTMLElementName.SPAN)). 세 배열의 길이가 어긋나면(예: 멤버 행과 무관한 span이
    // 컨테이너 안에 더 있으면) 조용히 어긋난 데이터가 만들어지는 취약한 구조이지만, 이 포팅은 Android 파싱
    // 로직을 그대로 미러하는 것이 브리프 목표이므로 동일한 인덱스 정렬 방식을 쓴다. 다만 Android는 인덱스
    // 불일치 시 catch(NullPointerException)로도 못 잡는 IndexOutOfBoundsException으로 전체 파싱이 죽을 수
    // 있는데, 여기서는 개별 인덱스만
    // 건너뛴다. stuNum/dept/div/regDate는 Android도 이 경로에서는 채우지 않는(3-인자 MemberItem 생성자만
    // 쓰는) 필드라 nil로 둔다 — UserDialogView가 옵셔널 nil-safe 처리해야 하는 이유이기도 하다.
    //
    // Android는 이 try 블록에서 getFirstElementByClass("paging")의 "현재 선택 목록" 타이틀도 함께 추출하지만
    // (`page` 지역변수), 그 값을 이후 어디에도 쓰지 않는 죽은 코드다 — 여기서는 의도적으로 이식하지 않는다.
    private static func parseMembers(from html: String) -> [MemberItem] {
        guard let container = HtmlUtil.elementById("member_list", in: html) else {
            return []
        }
        let inputTags = GroupRemoteDataSource.allTags(withAttribute: "name", equalTo: "memberIdCheck", in: container)
        let imgTags = GroupRemoteDataSource.allTags(withAttribute: "title", equalTo: "프로필", in: container)
        let names = HtmlUtil.cells(in: container, tag: "span")
        var items: [MemberItem] = []

        for i in 0..<inputTags.count {
            guard i < imgTags.count, i < names.count,
                  let rawSrc = HtmlUtil.attribute("src", in: imgTags[i]),
                  let uid = GroupRemoteDataSource.extractUid(fromImageSrc: HtmlUtil.text(rawSrc)),
                  let value = HtmlUtil.attribute("value", in: inputTags[i]) else {
                continue
            }
            items.append(MemberItem(uid: uid, name: names[i], value: value, stuNum: nil, dept: nil, div: nil, regDate: nil))
        }
        return items
    }

    // Android "imageUrl.substring(imageUrl.indexOf("id=") + "id=".length(), imageUrl.lastIndexOf("&ext"))"
    // 그대로 — LMS가 내려주는 "...user_image_view.acl?id={uid}&ext=.jpg" 형태를 역파싱한다.
    // 3차 Task 7: UserRemoteDataSource.fetchManagedMembers도 동일한 src 형식(id=~&ext)을 역파싱해야 해서
    // private을 걷어내 모듈 내부(같은 타깃)에서 재사용한다(브리프 "기존 extractUid(fromImageSrc:) 재사용").
    static func extractUid(fromImageSrc src: String) -> String? {
        guard let idRange = src.range(of: "id="),
              let extRange = src.range(of: "&ext", options: .backwards),
              idRange.upperBound <= extRange.lowerBound else {
            return nil
        }
        return String(src[idRange.upperBound..<extRange.lowerBound])
    }

    // HtmlUtil에는 없는 "임의 태그 중 특정 속성=값을 가진 여는 태그 전부"를 찾는 로컬 헬퍼(HtmlUtil.blocks는
    // 닫는 태그를 요구해 self-closing input에는 쓸 수 없고, attribute류는 이미 찾은 태그 문자열 안에서
    // 속성값만 읽는다) — memberIdCheck 체크박스와 title=프로필 이미지 태그 조회에 함께 쓴다.
    private static func allTags(withAttribute name: String, equalTo value: String, in html: String) -> [String] {
        let pattern = "<[a-zA-Z0-9]+\\b[^>]*\\b\(name)=[\"']\(NSRegularExpression.escapedPattern(for: value))[\"'][^>]*>"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))

        return matches.compactMap { match in
            guard let range = Range(match.range, in: html) else {
                return nil
            }
            return String(html[range])
        }
    }
}
