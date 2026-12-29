//
//  ProfileRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.ProfileRemoteDataSource 대응 — 학교 정보 동기화(Cloud Function)와 프로필 사진
//

import Foundation
import FirebaseDatabase
import FirebaseFunctions
import FirebaseStorage

final class ProfileRemoteDataSource {
    private static let functionsRegion = "asia-northeast3"

    private static let notConfiguredMessage = "Firebase가 설정되지 않았습니다."

    // 서버가 학교에서 정보를 받아 Users/{uid}에 저장하고 저장한 값을 돌려준다.
    // 종합정보시스템은 여러 화면을 거쳐야 해서 KNU보다 오래 기다린다(서버 제한 60초).
    func syncSchoolProfile(password: String, completion: @escaping (Resource<[String: Any]?>) -> Void) {
        guard FirebaseRef.isConfigured else {
            completion(.error(ProfileRemoteDataSource.notConfiguredMessage))
            return
        }
        let callable = Functions.functions(region: ProfileRemoteDataSource.functionsRegion).httpsCallable("syncSchoolProfile")

        callable.timeoutInterval = 65
        completion(.loading)
        callable.call(["password": password]) { result, error in
            if let error = error {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(result?.data as? [String: Any]))
            }
        }
    }

    func fetchSchoolProfile(uid: String, completion: @escaping (Resource<[String: Any]?>) -> Void) {
        guard let root = FirebaseRef.database() else {
            completion(.error(ProfileRemoteDataSource.notConfiguredMessage))
            return
        }
        completion(.loading)
        root.child("Users").child(uid).getData { error, snapshot in
            if let error = error {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(snapshot?.value as? [String: Any]))
            }
        }
    }

    func updateProfileVisibility(uid: String, visibility: ProfileVisibility, completion: @escaping (Resource<ProfileVisibility>) -> Void) {
        guard let root = FirebaseRef.database() else {
            completion(.error(ProfileRemoteDataSource.notConfiguredMessage))
            return
        }
        completion(.loading)
        root.child("Users").child(uid).updateChildValues(visibility.toMap()) { error, _ in
            if let error = error {
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(visibility))
            }
        }
    }

    // 표시하는 쪽이 uid로 URL을 만들므로(EndPoint.userImage) 경로를 uid로 고정하고 덮어쓴다.
    func uploadProfileImage(uid: String, imageData: Data, completion: @escaping (Resource<String>) -> Void) {
        guard FirebaseRef.isConfigured else {
            completion(.error(ProfileRemoteDataSource.notConfiguredMessage))
            return
        }
        let metadata = StorageMetadata()

        metadata.contentType = "image/jpeg"
        completion(.loading)
        Storage.storage().reference(withPath: "profile_images").child("\(uid).jpg").putData(imageData, metadata: metadata) { _, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion(.error(error.localizedDescription))
                } else {
                    completion(.success(uid))
                }
            }
        }
    }
}
