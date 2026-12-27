//
//  RequestViewModel.swift
//  YuMinigroup
//
//  Android viewmodel/RequestViewModel.java 대응 — 가입신청중 화면의 상태. 승인 대기 그룹은 Firebase에서
//  한 번에 모두 읽으므로(Android도 LIMIT/offset을 쿼리에 쓰지 않는다) 페이징 상태를 두지 않는다.
//

import Foundation

final class RequestViewModel: ObservableObject {
    struct State {
        var items: [GroupItem] = []
        var isLoading = false
        var message: String?
    }

    @Published var state = State()

    private let repository: GroupRepository

    init(repository: GroupRepository = GroupRepository()) {
        self.repository = repository
        refresh()
    }

    func refresh() {
        guard !state.isLoading else {
            return
        }
        repository.fetchJoinRequestGroups { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let items):
                self.state.isLoading = false
                self.state.items = items
            case .error(let message, _):
                self.state.isLoading = false
                self.state.message = message
            }
        }
    }
}
