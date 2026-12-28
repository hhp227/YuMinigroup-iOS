//
//  GroupRepository.swift
//  YuMinigroup
//
//  GroupRemoteDataSource를 그대로 위임하는 순수 패스스루 — UserRepository.swift와 동일한 경계 계층.
//

import Foundation
import UIKit

final class GroupRepository {
    private let remote = GroupRemoteDataSource()

    func fetchJoinedGroups(completion: @escaping (Resource<[GroupItem]>) -> Void) {
        remote.fetchJoinedGroups(completion: completion)
    }

    // 그룹찾기(FindGroupView) 목록. 페이징 종료는 isGroupPagingStopped로 조회한다.
    func fetchNotJoinedGroups(limit: Int, completion: @escaping (Resource<[GroupItem]>) -> Void) {
        remote.fetchNotJoinedGroups(limit: limit, completion: completion)
    }

    // 메인화면의 추천 모임(GroupMainView).
    func fetchRecommendedGroups(joinedCount: Int, completion: @escaping (Resource<[GroupItem]>) -> Void) {
        remote.fetchRecommendedGroups(joinedCount: joinedCount, completion: completion)
    }

    // 가입한 그룹이 없을 때 메인화면의 인기 모임(GroupMainView).
    func fetchPopularGroups(completion: @escaping (Resource<[GroupItem]>) -> Void) {
        remote.fetchPopularGroups(completion: completion)
    }

    // 가입신청중(RequestView) 목록.
    func fetchJoinRequestGroups(completion: @escaping (Resource<[GroupItem]>) -> Void) {
        remote.fetchJoinRequestGroups(completion: completion)
    }

    // Android isStopRequestMore() 대응 — 화면이 다음 페이지 요청 전에 확인한다.
    var isGroupPagingStopped: Bool {
        remote.isGroupPagingStopped
    }

    // 새로고침 시 그룹찾기 페이징을 처음으로 되돌린다.
    func resetGroupPaging() {
        remote.resetGroupPaging()
    }

    // 가입신청(GroupInfoDialogView, TYPE_REQUEST).
    func registerGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        remote.registerGroup(key: key, completion: completion)
    }

    // 신청취소(GroupInfoDialogView, TYPE_CANCEL).
    func cancelJoinRequest(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        remote.cancelJoinRequest(key: key, completion: completion)
    }

    // 그룹 생성(CreateGroupView) — 커버 Storage 업로드(있을 때만) → Firebase 원자 기록.
    func addGroup(title: String,
                  description: String,
                  joinType: String,
                  image: UIImage?,
                  completion: @escaping (Resource<(key: String?, group: GroupItem)>) -> Void) {
        remote.addGroup(title: title, description: description, joinType: joinType, image: image, completion: completion)
    }

    // Task 7(3차): 모임정보 프리필(DefaultSettingView) — 그룹 설정 초기 로드.
    func fetchGroupSetting(key: String?, completion: @escaping (Resource<(name: String, description: String, joinType: String)>) -> Void) {
        remote.fetchGroupSetting(key: key, completion: completion)
    }

    // 모임정보 저장(DefaultSettingView "수정") — 커버 Storage 업로드(있을 때만) → Firebase Groups/{key} 표적 갱신.
    func updateGroup(key: String?,
                      title: String,
                      description: String,
                      joinType: String,
                      image: UIImage?,
                      completion: @escaping (Resource<(name: String, description: String, joinType: String, imageURL: String?)>) -> Void) {
        remote.updateGroup(key: key, title: title, description: description, joinType: joinType, image: image, completion: completion)
    }

    func leaveGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        remote.leaveGroup(key: key, completion: completion)
    }

    func deleteGroup(key: String?, completion: @escaping (Resource<Bool>) -> Void) {
        remote.deleteGroup(key: key, completion: completion)
    }
}
