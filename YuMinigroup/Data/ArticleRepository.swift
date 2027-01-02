//
//  ArticleRepository.swift
//  YuMinigroup
//
//  ArticleRemoteDataSource를 그대로 위임하는 순수 패스스루 — GroupRepository.swift/UserRepository.swift와
//  동일한 경계 계층. stopRequestMore는 ArticleRemoteDataSource가 마지막 fetchArticles(limit:) 호출
//  이후 갱신한 값을 그대로 읽어 넘긴다(Android ArticleRepository.isStopRequestMore() 대응).
//

import UIKit

final class ArticleRepository {
    private let remote: ArticleRemoteDataSource

    // groupKey 없이 만들면 그룹 하나에 묶이지 않는 조회(fetchRecentArticles)만 쓸 수 있다.
    init(groupKey: String? = nil) {
        remote = ArticleRemoteDataSource(groupKey: groupKey)
    }

    var stopRequestMore: Bool {
        remote.stopRequestMore
    }

    func resetPaging() {
        remote.resetPaging()
    }

    func fetchArticles(limit: Int, completion: @escaping (Resource<[ArticleItem]>) -> Void) {
        remote.fetchArticles(limit: limit, completion: completion)
    }

    func fetchRecentArticles(groups: [GroupItem], limit: Int, completion: @escaping (Resource<[RecentArticleItem]>) -> Void) {
        remote.fetchRecentArticles(groups: groups, limit: limit, completion: completion)
    }

    func fetchArticle(articleKey: String?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        remote.fetchArticle(articleKey: articleKey, completion: completion)
    }

    func addArticle(title: String, content: String, imageUrls: [String], youtube: YouTubeItem?, poll: PollItem?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        remote.addArticle(title: title, content: content, imageUrls: imageUrls, youtube: youtube, poll: poll, completion: completion)
    }

    func setArticle(articleKey: String?, title: String, content: String, imageUrls: [String], youtube: YouTubeItem?, poll: PollItem?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        remote.setArticle(articleKey: articleKey, title: title, content: content, imageUrls: imageUrls, youtube: youtube, poll: poll, completion: completion)
    }

    func deleteArticle(articleKey: String?, completion: @escaping (Resource<Bool>) -> Void) {
        remote.deleteArticle(articleKey: articleKey, completion: completion)
    }

    func observePoll(articleKey: String?, completion: @escaping (Resource<PollItem?>) -> Void) {
        remote.observePoll(articleKey: articleKey, completion: completion)
    }

    func removePollObserver() {
        remote.removePollObserver()
    }

    // optionIndex가 nil이면 투표를 취소한다.
    func vote(articleKey: String?, pollCreatedAt: Int64, optionIndex: Int?, completion: @escaping (Resource<Int?>) -> Void) {
        remote.vote(articleKey: articleKey, pollCreatedAt: pollCreatedAt, optionIndex: optionIndex, completion: completion)
    }

    func uploadImage(_ image: UIImage, completion: @escaping (Result<String, Error>) -> Void) {
        remote.uploadImage(image, completion: completion)
    }
}
