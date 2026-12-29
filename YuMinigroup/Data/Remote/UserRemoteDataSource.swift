//
//  UserRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.UserRemoteDataSource(멤버 목록, 회원 관리) 대응.
//  LMS가 폐쇄되어 Android와 같은 Firebase 구현으로 바꿨다. 로그인은 AuthRemoteDataSource가 맡는다.
//   - Groups/{key}/members          : {uid: true=가입, false=승인 대기}
//   - Groups/{key}/joinTimes/{uid}  : 가입(승인 대기 중이면 신청) 시각
//   - Users/{uid}                   : 이름, 이메일, 학과(department), 학번(userNumber)
//  프로필 사진은 ProfileRemoteDataSource가 맡는다.
//

import Foundation
import FirebaseDatabase

final class UserRemoteDataSource {
    // 멤버 목록 페이징 상태 — 마지막으로 읽은 페이지에서 가장 앞선 uid.
    private var lastKey: String?

    private(set) var stopRequestMore = false

    // MARK: - 멤버 목록 (Tab3View)

    func resetMemberPaging() {
        lastKey = nil
        stopRequestMore = false
    }

    func fetchMembers(groupKey: String?, limit: Int, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        completion(.loading)
        guard let groupKey = groupKey, !groupKey.isEmpty, let root = FirebaseRef.database() else {
            completion(.error(UserRemoteDataSource.membersFailureMessage))
            return
        }
        fetchMemberPage(membersRef: root.child("Groups").child(groupKey).child("members"), root: root, limit: limit, completion: completion)
    }

    private static let membersFailureMessage = "회원 목록을 불러오지 못했습니다."

    // 값이 false면 승인 대기 중이므로 멤버가 아니다. 한 페이지가 모두 승인 대기면 보여줄 멤버가 나오거나
    // 끝에 닿을 때까지 다음 페이지를 이어서 읽는다.
    private func fetchMemberPage(membersRef: DatabaseReference,
                                 root: DatabaseReference,
                                 limit: Int,
                                 completion: @escaping (Resource<[MemberItem]>) -> Void) {
        var query = membersRef.queryOrderedByKey()

        if let lastKey = lastKey {
            query = query.queryEnding(beforeValue: lastKey)
        }
        query.queryLimited(toLast: UInt(limit)).observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else {
                return
            }
            let children = snapshot.children.compactMap { $0 as? DataSnapshot }
            let uids = Array(children.filter { $0.value as? Bool == true }.map { $0.key }.reversed())

            if let first = children.first {
                self.lastKey = first.key
            }
            self.stopRequestMore = children.count < limit
            if uids.isEmpty && !self.stopRequestMore {
                self.fetchMemberPage(membersRef: membersRef, root: root, limit: limit, completion: completion)
            } else {
                UserRemoteDataSource.fetchProfiles(uids: uids, root: root) { profiles in
                    completion(.success(uids.map { uid in
                        MemberItem(uid: uid, name: profiles[uid]?.name ?? uid, value: "", stuNum: nil, dept: nil, div: nil, regDate: nil)
                    }))
                }
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // Android getUserName 대응 — Users/{uid}에 등록된 이름. 등록된 이름이 없으면 nil을 넘긴다.
    func fetchUserName(uid: String, completion: @escaping (Resource<String?>) -> Void) {
        completion(.loading)
        guard let root = FirebaseRef.database() else {
            completion(.error("사용자 정보를 불러오지 못했습니다."))
            return
        }
        root.child("Users").child(uid).child("name").observeSingleEvent(of: .value, with: { snapshot in
            completion(.success(snapshot.value as? String))
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // 멤버 정보 창에 보여줄 학과, 입학년도, 역할, 가입일. 없거나 읽지 못한 값은 nil이다. (Android getMemberInfo 대응)
    // 전화번호처럼 보여주지 않는 값까지 내려받지 않도록 Users/{uid} 전체 대신 필요한 항목만 읽는다.
    func fetchMemberInfo(groupKey: String?, uid: String, completion: @escaping (Resource<MemberItem>) -> Void) {
        completion(.loading)
        guard let groupKey = groupKey, !groupKey.isEmpty, !uid.isEmpty, let root = FirebaseRef.database() else {
            completion(.error("멤버 정보를 불러오지 못했습니다."))
            return
        }
        let userReference = root.child("Users").child(uid)
        let groupReference = root.child("Groups").child(groupKey)
        let references = [
            "department": userReference.child("department"),
            "userNumber": userReference.child("userNumber"),
            "authorUid": groupReference.child("authorUid"),
            "timestamp": groupReference.child("timestamp"),
            "joinTime": groupReference.child("joinTimes").child(uid)
        ]
        // 본인이 비공개로 바꾼 값은 읽지 않는다. 공개 여부를 확인하지 못해도 읽지 않는다
        let visibilityReferences = [
            "department": userReference.child(ProfileVisibility.departmentPublicKey),
            "userNumber": userReference.child(ProfileVisibility.userNumberPublicKey)
        ]
        let dispatchGroup = DispatchGroup()
        var values = [String: Any]()

        for (name, reference) in references {
            let read = {
                reference.observeSingleEvent(of: .value, with: { snapshot in
                    values[name] = snapshot.value
                    dispatchGroup.leave()
                }, withCancel: { _ in
                    dispatchGroup.leave()
                })
            }

            dispatchGroup.enter()
            if let visibilityReference = visibilityReferences[name] {
                visibilityReference.observeSingleEvent(of: .value, with: { snapshot in
                    if snapshot.value as? Bool == false {
                        dispatchGroup.leave()
                    } else {
                        read()
                    }
                }, withCancel: { _ in
                    dispatchGroup.leave()
                })
            } else {
                read()
            }
        }
        dispatchGroup.notify(queue: .main) {
            let isAuthor = values["authorUid"] as? String == uid
            // 가입 시각을 기록하기 전에 만든 그룹이면 그룹을 만든 사람만 그룹 생성 시각으로 대신한다
            let joinTime = values["joinTime"] as? NSNumber ?? (isAuthor ? values["timestamp"] as? NSNumber : nil)

            completion(.success(MemberItem(
                uid: uid,
                name: "",
                value: "",
                stuNum: UserRemoteDataSource.admissionYear(values["userNumber"]),
                dept: (values["department"] as? String)?.trimmingCharacters(in: .whitespaces),
                div: isAuthor ? "운영자" : nil,
                regDate: joinTime.map {
                    DateUtil.format(Date(timeIntervalSince1970: $0.doubleValue / 1000), pattern: "yyyy.MM.dd")
                }
            )))
        }
    }

    // 학번 전체는 보여주지 않고 입학년도만 쓴다 (예: 2021123456 → 21학번).
    // 연도로 시작하는 10자리가 아니면 입학년도를 알 수 없으므로 nil을 돌려준다.
    private static func admissionYear(_ userNumber: Any?) -> String? {
        let number = (userNumber as? String ?? (userNumber as? NSNumber)?.stringValue ?? "").trimmingCharacters(in: .whitespaces)

        guard number.range(of: "^(19|20)[0-9]{8}$", options: .regularExpression) != nil,
              let year = Int(number.prefix(4)), year <= Calendar(identifier: .gregorian).component(.year, from: Date()) else {
            return nil
        }
        return "\(number.dropFirst(2).prefix(2))학번"
    }

    // Users/{uid}를 하나씩 읽고, 모두 끝나면 한 번만 부른다. 읽지 못한 사용자는 결과에서 빠진다.
    static func fetchProfiles(uids: [String],
                                      root: DatabaseReference,
                                      completion: @escaping ([String: (name: String, email: String?)]) -> Void) {
        guard !uids.isEmpty else {
            completion([:])
            return
        }
        var profiles: [String: (name: String, email: String?)] = [:]
        var remaining = uids.count
        let finish: () -> Void = {
            remaining -= 1
            if remaining == 0 {
                completion(profiles)
            }
        }

        for uid in uids {
            root.child("Users").child(uid).observeSingleEvent(of: .value, with: { snapshot in
                let map = snapshot.value as? [String: Any]
                let email = map?["email"] as? String

                profiles[uid] = (name: UserRemoteDataSource.displayName(name: map?["name"] as? String, email: email, uid: uid), email: email)
                finish()
            }, withCancel: { _ in
                finish()
            })
        }
    }

    // 구버전 Android가 저장한 사용자는 name이 없으므로 이메일 아이디 → uid 순으로 물러난다.
    private static func displayName(name: String?, email: String?, uid: String) -> String {
        if let name = name, !name.isEmpty {
            return name
        } else if let email = email, let atIndex = email.firstIndex(of: "@"), atIndex > email.startIndex {
            return String(email[..<atIndex])
        } else {
            return uid
        }
    }

    // MARK: - 회원 관리 (MemberManagementView)

    // 관리자(그룹을 만든 사람), 가입대기, 회원 순으로 두고 같은 구분 안에서는 이름순으로 정렬한다.
    func fetchManagedMembers(groupKey: String?, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        completion(.loading)
        guard let groupKey = groupKey, !groupKey.isEmpty, let root = FirebaseRef.database() else {
            completion(.error(UserRemoteDataSource.membersFailureMessage))
            return
        }
        root.child("Groups").child(groupKey).observeSingleEvent(of: .value, with: { snapshot in
            let authorUid = snapshot.childSnapshot(forPath: "authorUid").value as? String
            let groupTimestamp = snapshot.childSnapshot(forPath: "timestamp").value as? NSNumber
            let joinTimes = snapshot.childSnapshot(forPath: "joinTimes").value as? [String: NSNumber] ?? [:]
            var members: [String: Bool] = [:]

            for case let member as DataSnapshot in snapshot.childSnapshot(forPath: "members").children {
                members[member.key] = member.value as? Bool == true
            }
            UserRemoteDataSource.fetchProfiles(uids: Array(members.keys), root: root) { profiles in
                let rank: (String) -> Int = { uid in
                    uid == authorUid ? 0 : members[uid] == true ? 2 : 1
                }
                let items = members.keys.map { uid -> MemberItem in
                    // 가입 시각 기록이 생기기 전에 만든 그룹의 관리자는 그룹 생성 시각으로 대신한다.
                    let joinTime = joinTimes[uid] ?? (uid == authorUid ? groupTimestamp : nil)

                    return MemberItem(
                        uid: uid,
                        name: profiles[uid]?.name ?? uid,
                        value: "",
                        stuNum: nil,
                        dept: profiles[uid]?.email,
                        div: ["관리자", "가입대기", "회원"][rank(uid)],
                        regDate: joinTime.map {
                            DateUtil.format(Date(timeIntervalSince1970: $0.doubleValue / 1000), pattern: "yyyy.MM.dd HH:mm")
                        } ?? "-",
                        isPending: rank(uid) == 1
                    )
                }

                completion(.success(items.sorted { lhs, rhs in
                    let lhsRank = rank(lhs.uid)
                    let rhsRank = rank(rhs.uid)

                    return lhsRank != rhsRank ? lhsRank < rhsRank : lhs.name < rhs.name
                }))
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    func approveMember(groupKey: String?, uid: String, completion: @escaping (Resource<Bool>) -> Void) {
        updatePendingMember(groupKey: groupKey, uid: uid, completion: completion) { groupKey in
            [
                "Groups/\(groupKey)/members/\(uid)": true,
                "Groups/\(groupKey)/joinTimes/\(uid)": ServerValue.timestamp(),
                "UserGroupList/\(uid)/\(groupKey)": true
            ]
        }
    }

    // 신청할 때 늘어난 memberCount도 되돌린다.
    func rejectMember(groupKey: String?, uid: String, completion: @escaping (Resource<Bool>) -> Void) {
        updatePendingMember(groupKey: groupKey, uid: uid, completion: completion) { groupKey in
            [
                "Groups/\(groupKey)/members/\(uid)": NSNull(),
                "Groups/\(groupKey)/joinTimes/\(uid)": NSNull(),
                "Groups/\(groupKey)/memberCount": ServerValue.increment(-1),
                "UserGroupList/\(uid)/\(groupKey)": NSNull()
            ]
        }
    }

    // 아직 승인 대기 중일 때만 반영한다. 그 사이 신청을 취소했거나 이미 처리했으면 그대로 둔다.
    private func updatePendingMember(groupKey: String?,
                                     uid: String,
                                     completion: @escaping (Resource<Bool>) -> Void,
                                     updates: @escaping (String) -> [String: Any]) {
        guard let groupKey = groupKey, !groupKey.isEmpty, let root = FirebaseRef.database() else {
            completion(.error("그룹 정보가 없습니다."))
            return
        }
        completion(.loading)
        root.child("Groups/\(groupKey)/members/\(uid)").observeSingleEvent(of: .value, with: { snapshot in
            guard let isJoined = snapshot.value as? Bool, !isJoined else {
                completion(.error("이미 처리되었거나 취소된 신청입니다."))
                return
            }
            root.updateChildValues(updates(groupKey)) { error, _ in
                if let error = error {
                    completion(.error(error.localizedDescription))
                } else {
                    completion(.success(true))
                }
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }
}
