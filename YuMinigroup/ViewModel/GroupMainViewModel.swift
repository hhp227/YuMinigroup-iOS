//
//  GroupMainViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.GroupMainViewModel 대응 — 가입한 그룹 목록 + 로딩/메시지 상태. Android는 목록이
//  비면 인기 그룹 슬라이더(fetchPopularGroupList)로 대체하지만, 이번 태스크 범위는 브리프가 명시한
//  "빈 상태 배너"까지만이라 인기 그룹 캐러셀은 이식하지 않는다(GroupMainFragment/GroupGridAdapter의
//  광고·슬라이더·헤더 로직 전체가 범위 밖 — task-10-report.md 참고).
//
//  가입한 그룹이 있으면 이어서 새로운 소식(recentArticles)과 추천 모임(recommendedGroups)을 읽는다.
//
//  fetchGroups()는 가입한 그룹 전체를 Firebase에서 한 번에 읽는다(Android와 동일하게 페이징 없음).
//

import Foundation

final class GroupMainViewModel: ObservableObject {
    struct State {
        var groups: [GroupItem] = []
        var recentArticles: [RecentArticleItem]?   // nil이면 아직 불러오지 못한 것 — 화면은 섹션을 숨긴다
        var recommendedGroups: [GroupItem] = []
        var isLoading = false
        var message: String?
    }

    @Published var state = State()

    private static let recentArticleLimit = 3

    private let groupRepository: GroupRepository
    private let articleRepository: ArticleRepository

    // 새로고침이 겹치면 늦게 도착한 이전 응답은 버린다.
    private var recentArticlesRequestId = 0
    private var recommendedGroupsRequestId = 0

    init(groupRepository: GroupRepository = GroupRepository(), articleRepository: ArticleRepository = ArticleRepository()) {
        self.groupRepository = groupRepository
        self.articleRepository = articleRepository
        fetchGroups()
    }

    // Android GroupMainViewModel.fetchDataTask()/refresh() 대응(둘 다 동일 호출이라 하나로 합쳤다).
    func fetchGroups() {
        groupRepository.fetchJoinedGroups { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let groups):
                self.state.isLoading = false
                self.state.groups = groups
                self.fetchRecentArticles()
                self.fetchRecommendedGroups()
            case .error(let message, let groups):
                self.state.isLoading = false
                self.state.message = message
                if let groups = groups {
                    self.state.groups = groups
                }
            }
        }
    }

    // 그룹이나 게시글 화면에서 돌아왔을 때도 GroupMainView가 다시 부른다.
    func fetchRecentArticles() {
        guard !state.groups.isEmpty else {
            return
        }
        recentArticlesRequestId += 1
        let requestId = recentArticlesRequestId

        articleRepository.fetchRecentArticles(groups: state.groups, limit: GroupMainViewModel.recentArticleLimit) { [weak self] resource in
            guard let self = self, self.recentArticlesRequestId == requestId else {
                return
            }
            switch resource {
            case .loading:
                break
            case .success(let items):
                self.state.recentArticles = items
            case .error(let message, _):
                self.state.message = message
            }
        }
    }

    // 추천은 부가 정보라 실패해도 알리지 않는다.
    private func fetchRecommendedGroups() {
        guard !state.groups.isEmpty else {
            return
        }
        recommendedGroupsRequestId += 1
        let requestId = recommendedGroupsRequestId

        groupRepository.fetchRecommendedGroups(joinedCount: state.groups.count) { [weak self] resource in
            guard let self = self, self.recommendedGroupsRequestId == requestId, case .success(let groups) = resource else {
                return
            }
            self.state.recommendedGroups = groups
        }
    }
}
