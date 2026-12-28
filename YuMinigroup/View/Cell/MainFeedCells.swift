//
//  MainFeedCells.swift
//  YuMinigroup
//
//  메인화면 "새로운 소식"/"이런 모임은 어때요?" 섹션의 셀.
//  Android recent_article_item.xml, group_pager_item.xml 대응.
//

import SwiftUI

struct RecentArticleRow: View {
    let item: RecentArticleItem

    // 게시글 목록과 같이 유튜브 썸네일을 첫 이미지보다 우선한다.
    private var thumbnail: String? {
        if let youtubeId = item.article.youtubeId {
            return "https://i.ytimg.com/vi/\(youtubeId)/mqdefault.jpg"
        } else {
            return item.article.images.first
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.group.name)
                        .foregroundColor(.accentColor)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    if let timestamp = item.article.timestamp {
                        Text(DateUtil.relative(timestamp))
                            .foregroundColor(.secondary)
                            .fixedSize()
                    }
                }
                .font(.system(size: 12))

                Text(item.article.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                if !item.article.content.isEmpty {
                    Text(item.article.content)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Text(item.article.replyCount > 0 ? "댓글 \(item.article.replyCount)" : "댓글")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            if let thumbnail = thumbnail {
                RemoteImage(urlString: thumbnail)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 60, height: 60)
                    .clipped()
                    .cornerRadius(4)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// 커버를 꽉 채우고 아래쪽 그라데이션 위에 이름을 얹은 카드
struct RecommendedGroupCell: View {
    static let height: CGFloat = 180

    let group: GroupItem
    let width: CGFloat

    var body: some View {
        RemoteImage(urlString: group.image)
            .aspectRatio(contentMode: .fill)
            .frame(width: width, height: RecommendedGroupCell.height)
            .clipped()
            .overlay(
                // bg_gradient_group.xml: 위 절반은 투명, 아래로 갈수록 어두워진다.
                LinearGradient(
                    gradient: Gradient(colors: [.clear, .clear, .black.opacity(0.5)]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Text(group.name)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(20),
                alignment: .bottomLeading
            )
            .cornerRadius(4)
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(group.name)
    }
}
