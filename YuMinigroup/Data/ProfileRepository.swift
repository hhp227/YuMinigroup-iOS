//
//  ProfileRepository.swift
//  YuMinigroup
//
//  Android data.ProfileRepository 대응 — 받아온 학교 정보를 로컬 사용자 정보에 반영한다.
//

import UIKit

final class ProfileRepository {
    private let remote = ProfileRemoteDataSource()

    private let local = AuthLocalDataSource()

    var user: User? {
        local.user
    }

    // 학교에서 정보를 새로 받아온다. 최초 가입 직후와 프로필 화면의 동기화 버튼이 쓴다.
    func syncSchoolProfile(completion: @escaping (Resource<User>) -> Void) {
        guard let password = local.savedPassword, !password.isEmpty else {
            completion(.error("저장된 로그인 정보가 없습니다. 다시 로그인해주세요."))
            return
        }
        remote.syncSchoolProfile(password: password) { resource in
            self.storeProfile(resource, completion: completion)
        }
    }

    // Firebase에 저장해 둔 학교 정보를 읽는다.
    func fetchSchoolProfile(completion: @escaping (Resource<User>) -> Void) {
        guard let uid = user?.uid else {
            completion(.error("로그인이 필요합니다."))
            return
        }
        remote.fetchSchoolProfile(uid: uid) { resource in
            self.storeProfile(resource, completion: completion)
        }
    }

    func fetchProfileVisibility(completion: @escaping (Resource<ProfileVisibility>) -> Void) {
        guard let uid = user?.uid else {
            completion(.error("로그인이 필요합니다."))
            return
        }
        remote.fetchSchoolProfile(uid: uid) { resource in
            switch resource {
            case .loading:
                completion(.loading)
            case .success(let profile):
                completion(.success(ProfileVisibility(dictionary: profile)))
            case .error(let message, _):
                completion(.error(message))
            }
        }
    }

    func updateProfileVisibility(_ visibility: ProfileVisibility, completion: @escaping (Resource<ProfileVisibility>) -> Void) {
        guard let uid = user?.uid else {
            completion(.error("로그인이 필요합니다."))
            return
        }
        remote.updateProfileVisibility(uid: uid, visibility: visibility, completion: completion)
    }

    func uploadProfileImage(_ image: UIImage, completion: @escaping (Resource<String>) -> Void) {
        guard let uid = user?.uid else {
            completion(.error("로그인 정보를 찾을 수 없습니다."))
            return
        }
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            completion(.error("이미지 처리에 실패했습니다."))
            return
        }
        remote.uploadProfileImage(uid: uid, imageData: imageData, completion: completion)
    }

    private func storeProfile(_ resource: Resource<[String: Any]?>, completion: @escaping (Resource<User>) -> Void) {
        switch resource {
        case .loading:
            completion(.loading)
        case .success(let profile):
            // 응답을 기다리는 사이 로그아웃했으면 저장하지 않는다.
            guard var user = user else {
                completion(.error("로그인이 필요합니다."))
                return
            }
            if let profile = profile {
                if let name = profile["name"] as? String, !name.isEmpty {
                    user.name = name
                }
                user.number = profile["userNumber"] as? String
                user.department = profile["department"] as? String
                user.grade = profile["grade"] as? String
                user.phoneNumber = profile["phoneNumber"] as? String
                local.storeUser(user)
            }
            completion(.success(user))
        case .error(let message, _):
            completion(.error(message))
        }
    }
}
