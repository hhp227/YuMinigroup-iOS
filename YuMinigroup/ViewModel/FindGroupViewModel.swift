//
//  FindGroupViewModel.swift
//  YuMinigroup
//
//  Android viewmodel/FindGroupViewModel.java + ListViewModel<Map.Entry<String, GroupItem>> 대응 —
//  그룹찾기 화면의 페이징 상태. Android는 부모 클래스 ListViewModel이 offset/loading/requestMore/
//  endReached/message 5개 LiveData를 따로 들고 있는데, 여기서는 1차 관례(GroupMainViewModel 등)를
//  따라 State 구조체 하나로 합쳤다. LIMIT=15는 Android와 동일하고, 다음 페이지 위치(마지막 키)는
//  GroupRemoteDataSource가 들고 있다.
//
//  hasRequestMore는 "다음 페이지를 요청했다"는 뜻으로, 이미 보여준 항목이 있을 때 요청하면 true가 된다.
//  GroupListContent의 푸터 조건은 hasRequestMore && !isEndReached다.
//
//  isInitialLoading(스켈레톤 조건)은 이 VM이 계산하지 않는다 — FindGroupView가
//  "state.isLoading && !state.hasRequestMore"로 계산해 GroupListContent에 내려준다(브리프 인터페이스).
//

import Foundation

final class FindGroupViewModel: ObservableObject {
    struct State {
        var items: [GroupItem] = []
        var isLoading = false
        var hasRequestMore = false
        var isEndReached = false
        var message: String?
    }

    @Published var state = State()

    private static let limit = 15

    private let repository: GroupRepository

    init(repository: GroupRepository = GroupRepository()) {
        self.repository = repository
        fetchNextPage()
    }

    // Android "setRequestMore(!isStopRequestMore); if (!isStopRequestMore) fetch"를 옮기되, 화면 쪽
    // 중복 페이징 방지를 위해 isLoading/isEndReached도 함께 가드한다(브리프 지시).
    func fetchNextPage() {
        guard !state.isLoading, !state.isEndReached, !repository.isGroupPagingStopped else {
            return
        }
        repository.fetchNotJoinedGroups(limit: FindGroupViewModel.limit) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
                self.state.hasRequestMore = !self.state.items.isEmpty
            case .success(let newItems):
                self.state.isLoading = false
                self.state.items += newItems
                self.state.isEndReached = newItems.isEmpty || self.repository.isGroupPagingStopped
            case .error(let message, _):
                self.state.isLoading = false
                self.state.message = message
            }
        }
    }

    // 이미 신청하고 승인을 기다리는 그룹 — 다시 신청하는 대신 취소할 수 있게 한다.
    func isPending(_ group: GroupItem) -> Bool {
        guard let uid = PreferenceManager.shared.user?.uid else {
            return false
        }
        return group.members?[uid] == false
    }

    // Android refresh() 대응. 요청 중에 되돌리면 도착한 응답이 커서를 다시 옮겨 앞 페이지가 빠지므로 기다린다.
    func refresh() {
        guard !state.isLoading else {
            return
        }
        repository.resetGroupPaging()
        state.items = []
        state.isEndReached = false
        fetchNextPage()
    }
}
