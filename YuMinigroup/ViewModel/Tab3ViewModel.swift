//
//  Tab3ViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.Tab3ViewModel 대응 — 맴버 탭(그룹 멤버 그리드)의 상태+페이지네이션. GroupView가
//  자신의 StateObject로 이 VM을 소유하고 Tab3View에 주입한다(Tab1ViewModel/Tab2ViewModel과 동일 원칙 —
//  GroupViewModel은 탭 전환/collapse 같은 범용 UI 상태만 계속 담당한다).
//
//  페이지 위치와 끝 도달 여부는 UserRemoteDataSource가 관리한다. 페이지 크기(40)는 Android와 같다.
//

import Foundation

final class Tab3ViewModel: ObservableObject {
    struct State {
        var members: [MemberItem] = []
        var isLoading = false
        var isRefreshing = false
        var endReached = false
        var message: String?
    }

    @Published var state = State()

    private static let pageSize = 40

    private let groupKey: String?
    private let userRepository: UserRepository

    init(groupKey: String?, userRepository: UserRepository = UserRepository()) {
        self.groupKey = groupKey
        self.userRepository = userRepository
        fetchNextPage()
    }

    // Android Tab3Fragment의 RecyclerView 스크롤 리스너(더 이상 스크롤할 수 없을 때 fetchNextPage) 대응.
    // 이미 로딩 중이거나 더 가져올 페이지가 없으면 무시한다.
    func loadMore() {
        guard !state.isLoading, !state.endReached else {
            return
        }
        fetchNextPage()
    }

    // Android Tab3ViewModel.refresh() 대응 — 목록/페이지 위치/종료 상태를 초기화하고 첫 페이지를 다시 요청한다.
    // 읽는 중에 되돌리면 늦게 온 응답이 새 목록에 섞이므로 그동안은 무시한다.
    func refresh() {
        guard !state.isLoading else {
            return
        }
        state.isRefreshing = true
        state.members = []
        state.endReached = false
        userRepository.resetMemberPaging()
        fetchNextPage()
    }

    private func fetchNextPage() {
        state.isLoading = true
        userRepository.fetchMembers(groupKey: groupKey, limit: Tab3ViewModel.pageSize) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                break
            case .success(let members):
                self.state.isLoading = false
                self.state.isRefreshing = false
                self.state.members.append(contentsOf: members)
                self.state.endReached = self.userRepository.isMemberPagingStopped
            case .error(let message, let members):
                self.state.isLoading = false
                self.state.isRefreshing = false
                self.state.message = message
                // 실패한 페이지(예: 세션 만료)에서 endReached를 그대로 두면 마지막 셀 onAppear가 매번
                // loadMore()를 재호출해 같은 요청을 무한 반복한다 — 실패 시엔 더 이상 다음 페이지를
                // 시도하지 않도록 멈춘다(Tab1ViewModel에는 없는, 리뷰로 추가된 방어).
                self.state.endReached = true
                if let members = members {
                    self.state.members.append(contentsOf: members)
                }
            }
        }
    }
}
