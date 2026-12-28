//
//  RecentArticleItem.swift
//  YuMinigroup
//
//  Android dto/RecentArticleItem.java 대응 — 메인화면 "새로운 소식"의 한 줄(게시글 + 올라온 그룹).
//

import Foundation

struct RecentArticleItem: Identifiable {
    let group: GroupItem
    var article: ArticleItem

    var id: String {
        "\(group.key ?? group.id)/\(article.key ?? article.id)"
    }
}
