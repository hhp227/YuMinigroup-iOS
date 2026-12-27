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

    func syncProfile(completion: @escaping (Resource<String>) -> Void) {
        remote.syncProfile(completion: completion)
    }

    func updateProfileImage(imageData: Data, completion: @escaping (Resource<String>) -> Void) {
        remote.updateProfileImage(imageData: imageData, completion: completion)
    }

    // Task 7(3차): 그룹 설정 회원관리 탭(MemberManagementView).
    func fetchManagedMembers(groupId: String, completion: @escaping (Resource<[MemberItem]>) -> Void) {
        remote.fetchManagedMembers(groupId: groupId, completion: completion)
    }
}
