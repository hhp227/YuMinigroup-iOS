//
//  AuthRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.AuthRemoteDataSource 대응 — 영남대 통합로그인(SSO) + FirebaseAuth.
//  Auth.auth()는 Firebase가 구성되지 않으면 앱을 죽이므로, 호출 전에 FirebaseRef.isConfigured를
//  확인하는 것은 AuthRepository의 책임이다.
//

import Foundation
import FirebaseAuth

final class AuthRemoteDataSource {
    // SSO 앞단 게이트웨이가 요청 일부를 끊거나 400으로 돌려보낸다. 인증 처리 전 단계라 다시 시도해도
    // 로그인 실패 횟수가 늘지 않는다.
    private static let ssoMaxAttempts = 5

    private static let ssoRetryDelay: TimeInterval = 0.3

    var currentUser: FirebaseAuth.User? {
        Auth.auth().currentUser
    }

    // SSO는 재학생 검증 용도로만 쓴다 — LMS가 닫혀 cReturn_Url을 LMS로 보내지 않고, 세션 쿠키도 저장하지 않는다.
    func loginYUSSO(id: String, password: String, completion: @escaping (Result<Void, Error>) -> Void) {
        requestYUSSO(id: id, password: password, attempt: 1, completion: completion)
    }

    private func requestYUSSO(id: String, password: String, attempt: Int, completion: @escaping (Result<Void, Error>) -> Void) {
        let formParams = [
            "cReturn_Url": EndPoint.yuHome,
            "type": "lms",
            "p": "20112030550005B055003090F570256534A010F47070C4556045E18020750110",
            "login_gb": "0",
            "userId": id,
            "password": password
        ]
        let retryOrFail = { (canRetry: Bool) in
            if canRetry, attempt < AuthRemoteDataSource.ssoMaxAttempts {
                DispatchQueue.main.asyncAfter(deadline: .now() + AuthRemoteDataSource.ssoRetryDelay) {
                    self.requestYUSSO(id: id, password: password, attempt: attempt + 1, completion: completion)
                }
            } else {
                completion(.failure(AppError(message: "영남대 통합로그인 서버에 연결하지 못했습니다. 잠시 후 다시 시도해주세요.")))
            }
        }

        HttpClient.requestWithHeaders(EndPoint.login, method: "POST", headers: ["Referer": EndPoint.loginReferer], formParams: formParams) { result in
            switch result {
            case .failure(let error):
                retryOrFail((error as? URLError)?.code != .timedOut)
            case .success(let response):
                // 실패하면 login_guide.jsp로 넘기는 err_form(err_code/err_msg)이 200으로 내려온다.
                if let errorCode = AuthRemoteDataSource.inputValue(name: "err_code", in: response.body), !errorCode.isEmpty {
                    let message = AuthRemoteDataSource.inputValue(name: "err_msg", in: response.body) ?? ""

                    completion(.failure(AppError(message: message.isEmpty ? "아이디 또는 비밀번호가 올바르지 않습니다." : message)))
                    return
                }
                // err_code가 없다는 것만으로 통과시키면 게이트웨이 오류 페이지도 인증 성공이 되어, 남의 학번으로
                // 가입할 수 있다. SSO 서버가 직접 처리한 응답(SSO 쿠키를 발급)일 때만 성공으로 본다.
                let isHandledBySSO = response.setCookies.contains {
                    $0.hasPrefix("SESSIONID_SSO=") || $0.lowercased().hasPrefix("ssotoken=")
                }

                if (200..<400).contains(response.statusCode), isHandledBySSO, !response.body.contains("err_form") {
                    completion(.success(()))
                } else {
                    retryOrFail(true)
                }
            }
        }
    }

    private static func inputValue(name: String, in html: String) -> String? {
        guard let range = html.range(of: "<input\\b[^>]*\\bname=[\"']\(name)[\"'][^>]*>", options: [.regularExpression, .caseInsensitive]) else {
            return nil
        }
        return HtmlUtil.attribute("value", in: String(html[range])).map { HtmlUtil.text($0) }
    }

    func signIn(email: String, password: String, completion: @escaping (Result<FirebaseAuth.User, Error>) -> Void) {
        Auth.auth().signIn(withEmail: email, password: password) { authResult, error in
            if let firebaseUser = authResult?.user {
                completion(.success(firebaseUser))
            } else {
                completion(.failure(error ?? AppError(message: "로그인에 실패했습니다.")))
            }
        }
    }

    func register(email: String, password: String, completion: @escaping (Result<FirebaseAuth.User, Error>) -> Void) {
        Auth.auth().createUser(withEmail: email, password: password) { authResult, error in
            if let firebaseUser = authResult?.user {
                completion(.success(firebaseUser))
            } else {
                completion(.failure(error ?? AppError(message: "가입에 실패했습니다.")))
            }
        }
    }

    func updatePassword(_ newPassword: String, completion: @escaping (Result<FirebaseAuth.User, Error>) -> Void) {
        guard let firebaseUser = Auth.auth().currentUser else {
            completion(.failure(AppError(message: "로그인 상태가 아닙니다.")))
            return
        }
        firebaseUser.updatePassword(to: newPassword) { error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(firebaseUser))
            }
        }
    }

    func sendPasswordResetEmail(_ email: String, completion: @escaping (Result<Void, Error>) -> Void) {
        Auth.auth().sendPasswordReset(withEmail: email) { error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(()))
            }
        }
    }

    func reload(_ firebaseUser: FirebaseAuth.User, completion: @escaping (Error?) -> Void) {
        firebaseUser.reload { error in
            completion(error)
        }
    }

    func signOut() {
        try? Auth.auth().signOut()
    }

    // name은 서버가 학교에서 받은 실명으로 채우므로 여기서 덮어쓰지 않는다. 없으면 읽는 쪽이 이메일 아이디로 대신한다.
    // 멤버 목록이 uid로 이름을 찾을 수 있도록 Users/{uid}를 채운다. 로그인할 때마다 병합 갱신이라 다른 필드는 보존된다.
    func saveUser(uid: String, email: String) {
        FirebaseRef.database()?.child("Users").child(uid).updateChildValues(["uid": uid, "email": email])
    }
}
