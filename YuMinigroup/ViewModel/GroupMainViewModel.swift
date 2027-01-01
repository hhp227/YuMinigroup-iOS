//
//  GroupMainViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.GroupMainViewModel 대응 — 가입한 그룹 목록 + 로딩/메시지 상태. 목록이 비면
//  인기 모임(popularGroups)을 읽고, 가입한 그룹이 홀수면 남는 칸을 채울 네이티브 광고를 읽는다.
//
//  가입한 그룹이 있으면 이어서 새로운 소식(recentArticles)과 추천 모임(recommendedGroups)을 읽는다.
//
//  fetchGroups()는 가입한 그룹 전체를 Firebase에서 한 번에 읽는다(Android와 동일하게 페이징 없음).
//

import Foundation
import GoogleMobileAds

final class GroupMainViewModel: ObservableObject {
    struct State {
        var groups: [GroupItem] = []
        var recentArticles: [RecentArticleItem]?   // nil이면 아직 불러오지 못한 것 — 화면은 섹션을 숨긴다
        var recommendedGroups: [GroupItem] = []
        var popularGroups: [GroupItem] = []
        var nativeAd: NativeAd?
        var isLoading = false
        var message: String?

        // Android GroupGridAdapter.insertAdvertisement 대응 — 그룹이 홀수면 마지막 칸이 빈다.
        var hasAdvertisement: Bool {
            groups.count % 2 == 1
        }
    }

    @Published var state = State()

    private static let recentArticleLimit = 3

    // 받아둔 네이티브 광고는 1시간이 지나면 노출해도 집계되지 않는다.
    private static let nativeAdLifetime: TimeInterval = 60 * 60

    private let groupRepository: GroupRepository
    private let articleRepository: ArticleRepository
    private let nativeAdRepository: NativeAdRepository

    private var isNativeAdLoading = false
    private var nativeAdLoadedDate = Date.distantPast

    // 새로고침이 겹치면 늦게 도착한 이전 응답은 버린다.
    private var recentArticlesRequestId = 0
    private var recommendedGroupsRequestId = 0

    init(groupRepository: GroupRepository = GroupRepository(),
         articleRepository: ArticleRepository = ArticleRepository(),
         nativeAdRepository: NativeAdRepository = NativeAdRepository()) {
        self.groupRepository = groupRepository
        self.articleRepository = articleRepository
        self.nativeAdRepository = nativeAdRepository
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
                self.fetchPopularGroups()
                self.fetchNativeAd()
            case .error(let message, let groups):
                self.state.isLoading = false
                self.state.message = message
                if let groups = groups {
                    self.state.groups = groups
                }
            }
        }
    }

    func isPending(_ group: GroupItem) -> Bool {
        guard let uid = PreferenceManager.shared.user?.uid else {
            return false
        }
        return group.members?[uid] == false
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

    // 가입한 그룹이 하나도 없을 때만 빈 화면을 인기 모임으로 채운다. 부가 정보라 실패해도 알리지 않는다.
    private func fetchPopularGroups() {
        guard state.groups.isEmpty else {
            return
        }
        groupRepository.fetchPopularGroups { [weak self] resource in
            if case .success(let groups) = resource {
                self?.state.popularGroups = groups
            }
        }
    }

    // 광고 실패는 사용자에게 알리지 않는다. 화면에는 이전 광고나 빈 광고 칸이 남고 새로고침하면 다시 요청한다.
    private func fetchNativeAd() {
        let isValid = state.nativeAd != nil && Date().timeIntervalSince(nativeAdLoadedDate) < GroupMainViewModel.nativeAdLifetime

        guard state.hasAdvertisement, !isNativeAdLoading, !isValid else {
            return
        }
        isNativeAdLoading = true
        nativeAdRepository.fetchNativeAd { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                break
            case .success(let nativeAd):
                self.isNativeAdLoading = false
                self.nativeAdLoadedDate = Date()
                self.state.nativeAd = nativeAd
            case .error(let message, _):
                self.isNativeAdLoading = false
                print("광고를 불러오지 못했습니다: \(message)")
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
