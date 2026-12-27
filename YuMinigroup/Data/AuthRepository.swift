//
//  AuthRepository.swift
//  YuMinigroup
//
//  Android data.AuthRepository 대응 — Firebase 우선 로그인 오케스트레이션
//

import Foundation
import FirebaseAuth

final class AuthRepository {
    private static let emailDomain = "@yu.ac.kr"

    // 심사/테스트용 계정 — SSO를 거치지 않고 Firebase에 바로 가입
    private static let testUserId = "22000000"

    private static let testUserPassword = "TestUser"

    // AuthErrorCode의 Swift 표면이 SDK 버전마다 달라 raw 코드로 비교한다
    private static let authErrorDomain = "FIRAuthErrorDomain"

    private static let emailAlreadyInUseCode = 17007

    private static let invalidUserCodes = [17005, 17011, 17017, 17021] // userDisabled/userNotFound/invalidUserToken/userTokenExpired

    private static let notConfiguredMessage = "Firebase가 설정되지 않았습니다."

    private static let loginRequiredMessage = "로그인이 필요합니다."

    private let remote = AuthRemoteDataSource()

    private let local = AuthLocalDataSource()

    // Firebase 우선 로그인.
    // 1) Firebase signIn 성공 → 끝 (SSO 안 탐 — 평상시 경로)
    // 2) 실패 → 영남대 SSO로 재학생 인증 → Firebase 가입 (최초 로그인)
    // 3) 가입 충돌(이미 가입된 이메일) = 영남대 비밀번호 변경 → 이전 비밀번호로 로그인 후 updatePassword
    // 4) 이전 비밀번호가 없거나 실패 → 재설정 메일 발송
    func login(id: String, password: String, completion: @escaping (Resource<User>) -> Void) {
        completion(.loading)
        guard FirebaseRef.isConfigured else {
            completion(.error(AuthRepository.notConfiguredMessage))
            return
        }
        local.migrateLegacyPassword()
        remote.signIn(email: AuthRepository.email(for: id), password: password) { result in
            switch result {
            case .success(let firebaseUser):
                self.finishLogin(firebaseUser: firebaseUser, id: id, password: password, completion: completion)
            case .failure:
                if id == AuthRepository.testUserId && password == AuthRepository.testUserPassword {
                    self.register(id: id, password: password, completion: completion)
                } else {
                    self.verifyWithYUSSO(id: id, password: password, completion: completion)
                }
            }
        }
    }

    // 자동 로그인 — SSO 없이 Firebase 세션만 확인한다. 세션이 없으면 저장된 자격증명으로 조용히 재로그인한다
    // (구버전 업그레이드/세션 유실 복구). reload의 네트워크 오류는 통과시켜 오프라인 시작을 허용한다.
    func loginSilently(completion: @escaping (Resource<User>) -> Void) {
        completion(.loading)
        guard FirebaseRef.isConfigured else {
            completion(.error(AuthRepository.notConfiguredMessage))
            return
        }
        local.migrateLegacyPassword()
        guard let firebaseUser = remote.currentUser else {
            if let savedId = local.savedId, let savedPassword = local.savedPassword, local.user != nil {
                login(id: savedId, password: savedPassword, completion: completion)
            } else {
                completion(.error(AuthRepository.loginRequiredMessage))
            }
            return
        }
        remote.reload(firebaseUser) { error in
            if let error = error as NSError?,
               error.domain == AuthRepository.authErrorDomain,
               AuthRepository.invalidUserCodes.contains(error.code) {
                completion(.error("세션이 만료되었습니다. 다시 로그인해주세요."))
            } else if let user = self.local.user {
                completion(.success(user))
            } else {
                completion(.error(AuthRepository.loginRequiredMessage))
            }
        }
    }

    func logout() {
        NotificationHelper.shared.unregister()
        if FirebaseRef.isConfigured {
            remote.signOut()
        }
        local.clearUser()
        CookieStore.shared.clear()
    }

    private static func email(for id: String) -> String {
        id + emailDomain
    }

    private func verifyWithYUSSO(id: String, password: String, completion: @escaping (Resource<User>) -> Void) {
        remote.loginYUSSO(id: id, password: password) { result in
            switch result {
            case .success:
                self.register(id: id, password: password, completion: completion)
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }

    private func register(id: String, password: String, completion: @escaping (Resource<User>) -> Void) {
        remote.register(email: AuthRepository.email(for: id), password: password) { result in
            switch result {
            case .success(let firebaseUser):
                self.finishLogin(firebaseUser: firebaseUser, id: id, password: password, completion: completion)
            case .failure(let error):
                let nsError = error as NSError

                if nsError.domain == AuthRepository.authErrorDomain && nsError.code == AuthRepository.emailAlreadyInUseCode {
                    self.syncChangedPassword(id: id, newPassword: password, completion: completion)
                } else {
                    completion(.error(error.localizedDescription))
                }
            }
        }
    }

    // 영남대 인증은 통과했는데 가입이 충돌 → 영남대 비밀번호가 바뀐 계정
    private func syncChangedPassword(id: String, newPassword: String, completion: @escaping (Resource<User>) -> Void) {
        guard let savedId = local.savedId, savedId.lowercased() == id.lowercased(), let savedPassword = local.savedPassword else {
            sendResetEmail(id: id, completion: completion)
            return
        }
        guard savedPassword != newPassword else {
            // 비밀번호가 그대로인데 가입이 충돌 → 실제 변경이 아니라 Firebase 일시 장애(스로틀 등)
            completion(.error("일시적인 오류로 로그인하지 못했습니다. 잠시 후 다시 시도해주세요."))
            return
        }
        remote.signIn(email: AuthRepository.email(for: id), password: savedPassword) { result in
            switch result {
            case .success:
                self.updatePassword(id: id, newPassword: newPassword, completion: completion)
            case .failure:
                self.sendResetEmail(id: id, completion: completion)
            }
        }
    }

    private func updatePassword(id: String, newPassword: String, completion: @escaping (Resource<User>) -> Void) {
        remote.updatePassword(newPassword) { result in
            switch result {
            case .success(let firebaseUser):
                self.finishLogin(firebaseUser: firebaseUser, id: id, password: newPassword, completion: completion)
            case .failure:
                // 이전 비밀번호 signIn은 성공해 세션이 살아있는 상태 — 안내와 상태가 모순되지 않도록 정리
                self.remote.signOut()
                self.sendResetEmail(id: id, completion: completion)
            }
        }
    }

    private func sendResetEmail(id: String, completion: @escaping (Resource<User>) -> Void) {
        let email = AuthRepository.email(for: id)

        remote.sendPasswordResetEmail(email) { result in
            switch result {
            case .success:
                completion(.error("영남대 비밀번호가 변경되어 \(email)(영남대 웹메일)로 재설정 메일을 보냈습니다. 메일의 링크에서 새 비밀번호로 재설정한 뒤 다시 로그인해주세요."))
            case .failure:
                completion(.error("재설정 메일 발송에 실패했습니다. 잠시 후 다시 시도해주세요."))
            }
        }
    }

    private func finishLogin(firebaseUser: FirebaseAuth.User, id: String, password: String, completion: @escaping (Resource<User>) -> Void) {
        let email = AuthRepository.email(for: id)
        var user = User()

        // 이름/학번/전화번호 기본값은 Android finishLogin과 동일하다(LMS가 닫혀 실제 값을 가져올 수 없다)
        user.uid = firebaseUser.uid
        user.userId = id
        user.password = ""
        user.name = id
        user.number = "2022000000"
        user.phoneNumber = "010-0000-0000"
        user.email = email
        local.putCredentials(id: id, password: password)
        local.storeUser(user)
        remote.saveUser(uid: firebaseUser.uid, id: id, email: email)
        completion(.success(user))
    }
}
