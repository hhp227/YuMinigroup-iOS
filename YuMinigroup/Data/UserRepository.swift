//
//  UserRepository.swift
//  YuMinigroup
//
//  UserRemoteDataSource를 그대로 위임하는 순수 패스스루 — ViewModel이 DataSource를 직접 들지 않도록
//  경계만 제공한다. 로그인/로그아웃은 AuthRepository가 맡는다.
//

import Foundation

final class UserRepository {
    private let remote = UserRemoteDataSource()

    // 맴버 탭(Tab3View) 페이징이 끝에 닿았는지 여부.
    var isMemberPagingStopped: Bool {
        remote.stopRequestMore
    }

    func resetMemberPaging() {
        remote.resetMemberPaging()
    }

    func fetchMembers(groupKey: String?, limit: Int, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        remote.fetchMembers(groupKey: groupKey, limit: limit, completion: completion)
    }

    func fetchUserName(uid: String, completion: @escaping (Resource<String?>) -> Void) {
        remote.fetchUserName(uid: uid, completion: completion)
    }

    // 멤버 정보 창(UserDialogView).
    func fetchMemberInfo(groupKey: String?, uid: String, completion: @escaping (Resource<MemberItem>) -> Void) {
        remote.fetchMemberInfo(groupKey: groupKey, uid: uid, completion: completion)
    }

    // 그룹 설정 회원관리 탭(MemberManagementView).
    func fetchManagedMembers(groupKey: String?, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        remote.fetchManagedMembers(groupKey: groupKey, completion: completion)
    }

    func approveMember(groupKey: String?, uid: String, completion: @escaping (Resource<Bool>) -> Void) {
        remote.approveMember(groupKey: groupKey, uid: uid, completion: completion)
    }

    func rejectMember(groupKey: String?, uid: String, completion: @escaping (Resource<Bool>) -> Void) {
        remote.rejectMember(groupKey: groupKey, uid: uid, completion: completion)
    }
}
