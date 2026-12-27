//
//  SplashViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.SplashViewModel 대응 — 저장된 Firebase 세션을 확인해 자동 로그인한다.
//  오프라인이면 AuthRepository가 저장된 사용자로 통과시키고, 세션이 무효하거나 재로그인에 실패하면
//  로그인 화면으로 보낸다.
//

import Foundation
import Combine

final class SplashViewModel: ObservableObject {
    enum Result: Equatable {
        case success
        case failure
    }

    @Published var result: Result?

    @Published var message: String?

    private let authRepository: AuthRepository

    init(authRepository: AuthRepository = AuthRepository()) {
        self.authRepository = authRepository
    }

    func autoLogin() {
        authRepository.loginSilently { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                break
            case .success:
                self.result = .success
            case .error(let message, _):
                self.message = message
                self.result = .failure
            }
        }
    }
}
