//
//  NotificationViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.NotificationViewModel 대응 — 알림 목록 + 안 읽은 알림 여부(메인화면 종 아이콘과 공용).
//

import Foundation

final class NotificationViewModel: ObservableObject {
    struct State {
        var items: [NotificationItem] = []
        var isLoading = false
        var message: String?

        var hasUnread: Bool {
            items.contains { !$0.read }
        }
    }

    @Published var state = State()

    private let notificationRepository: NotificationRepository

    init(notificationRepository: NotificationRepository = NotificationRepository()) {
        self.notificationRepository = notificationRepository
        observeNotifications()
    }

    deinit {
        notificationRepository.removeObserver()
    }

    func markAsRead(_ item: NotificationItem) {
        if !item.read, let uid = PreferenceManager.shared.user?.uid {
            notificationRepository.markAsRead(uid: uid, key: item.key)
        }
    }

    private func observeNotifications() {
        guard let uid = PreferenceManager.shared.user?.uid else {
            return
        }
        notificationRepository.observeNotifications(uid: uid) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let items):
                self.state.isLoading = false
                self.state.items = items
            case .error:
                self.state.isLoading = false
                self.state.message = "알림을 불러오지 못했습니다."
            }
        }
    }
}
