//
//  MainViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.MainViewModel + activity.MainActivity 대응 — 드로어 라우팅 상태 + 로그아웃
//  (AuthRepository.logout). 로그아웃 후 .login 화면으로의 전환은 이 VM이 직접 하지 않는다 — ContentView가
//  PreferenceManager.userPublisher를 구독해 user가 nil이 되는 순간을 감지해 처리한다(Task 9 결정,
//  task-9-report.md 참고). user는 Task 19 ProfileView 왕복까지 포함해 항상 PreferenceManager의
//  현재 값을 반영하도록 userPublisher를 구독해 채운다(초기값도 CurrentValueSubject라 즉시 채워진다).
//

import Foundation
import Combine

// Android res/menu/activity_main_drawer.xml 항목 순서 그대로(로그아웃은 라우트가 아니라 액션이라 제외).
// CaseIterable 순서 = 드로어 노출 순서. chatList는 로그아웃 바로 위에 오도록 맨 뒤에 둔다.
enum MainRoute: CaseIterable, Equatable {
    case groupMain
    case univNotice
    case timetable
    case librarySeat
    case shuttleBus
    case chatList
}

final class MainViewModel: ObservableObject {
    @Published var route: MainRoute = .groupMain

    @Published var user: User?

    // 사용자에게 알려야 할 새 버전
    @Published private(set) var availableUpdate: AppUpdate?

    private let authRepository: AuthRepository

    private let appUpdateRepository: AppUpdateRepository

    private var cancellables = Set<AnyCancellable>()

    init(authRepository: AuthRepository, appUpdateRepository: AppUpdateRepository) {
        self.authRepository = authRepository
        self.appUpdateRepository = appUpdateRepository
        PreferenceManager.shared.userPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] user in
                self?.user = user
            }
            .store(in: &cancellables)
        fetchAvailableUpdate()
    }

    func clearAvailableUpdate() {
        availableUpdate = nil
    }

    func postponeUpdate(_ update: AppUpdate) {
        appUpdateRepository.postpone(update)
        clearAvailableUpdate()
    }

    // Android MainViewModel.logout() 대응. 화면 전환은 ContentView의 userPublisher 구독이 처리한다.
    func logout() {
        authRepository.logout()
    }

    // 업데이트 안내는 부가 기능이라 확인하지 못해도 알리지 않는다
    private func fetchAvailableUpdate() {
        appUpdateRepository.getAvailableUpdate { [weak self] result in
            if case .success(let update) = result {
                self?.availableUpdate = update
            }
        }
    }
}
