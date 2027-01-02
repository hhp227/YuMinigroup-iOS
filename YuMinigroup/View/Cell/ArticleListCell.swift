//
//  ArticleListCell.swift
//  YuMinigroup
//
//  Android adapter/ArticleListAdapter(article_item.xml) 대응 — 소식 탭 게시글 카드. 위쪽(프로필·제목·본문·
//  이미지)과 아래쪽 "댓글"은 게시글 상세로 가는 링크이고, "공유하기"만 별도 버튼이다. 링크 안에 버튼을 넣으면
//  탭이 겹치므로 링크와 버튼을 카드 안에 나란히 둔다.
//

import SwiftUI

struct ArticleListCell<Destination: View>: View {
    let article: ArticleItem
    let onShareClick: () -> Void
    // "댓글"로 들어가면 true — 상세 화면이 맨 아래에서 시작한다
    let destination: (_ scrollsToBottom: Bool) -> Destination

    var body: some View {
        VStack(spacing: 0) {
            NavigationLink(destination: destination(false)) {
                articleContent
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            divider
                .frame(height: 0.5)

            HStack(spacing: 0) {
                Button(action: onShareClick) {
                    actionLabel("공유하기")
                }
                .buttonStyle(.plain)

                divider
                    .frame(width: 0.5)

                NavigationLink(destination: destination(true)) {
                    actionLabel(article.replyCount > 0 ? "댓글 \(article.replyCount)" : "댓글")
                }
                .buttonStyle(.plain)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(4)
        .shadow(color: .black.opacity(0.24), radius: 2, y: 1)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private var articleContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                RemoteImage(urlString: EndPoint.userImage(uid: article.uid), placeholder: Image("user_image_view_circle"))
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 45, height: 45)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(article.name.isEmpty ? article.title : "\(article.title) - \(article.name)")
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)

                    if let timestamp = article.timestamp {
                        Text(DateUtil.dateString(timestamp))
                            .font(.system(size: 13))
                            .foregroundColor(Color(red: 160 / 255, green: 163 / 255, blue: 167 / 255)) // #a0a3a7
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 15)

            if !article.content.isEmpty {
                ArticleContentText(content: article.content)
            }

            // 유튜브가 있으면 썸네일을, 없으면 첫 이미지를 원본 비율로 카드 폭에 꽉 채운다.
            if let youtubeId = article.youtubeId {
                RemoteImage(urlString: "https://i.ytimg.com/vi/\(youtubeId)/mqdefault.jpg")
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay(
                        Image("video_mark")
                            .resizable()
                            .frame(width: 100, height: 100)
                    )
                    .padding(.top, 10)
            } else if let firstImage = article.images.first {
                RemoteImage(urlString: firstImage)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }

            if let poll = article.poll {
                pollSummary(poll)
            }
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Android ll_poll 대응 — 첨부한 투표의 제목과 요약. 투표는 상세 화면에서 한다.
    private func pollSummary(_ poll: PollItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.bar")
                .font(.system(size: 20))
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(poll.question)
                    .font(.system(size: 14, weight: .bold))

                Text(poll.summaryText)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(12)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color(uiColor: .systemGray3), lineWidth: 0.5)
        )
        .padding(.horizontal, 15)
        .padding(.top, 10)
    }

    private var divider: some View {
        Color(uiColor: .systemGray3)
    }

    private func actionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 14))
            .foregroundColor(.secondary)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
    }
}

// Android tv_content + tv_content_more 대응 — 본문은 4줄까지만 보이고, 잘렸을 때만 "...더보기"가 붙는다.
private struct ArticleContentText: View {
    let content: String

    @State private var isTruncated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(content)
                .font(.system(size: 14))
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(truncationReader)
                .padding(.top, 10)
                .padding(.bottom, 5)

            if isTruncated {
                Text("     ...더보기")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 15)
    }

    // 같은 폭에서 줄 제한 없이 그린 높이가 실제 보이는 높이보다 크면 잘린 것이다.
    private var truncationReader: some View {
        GeometryReader { visible in
            Text(content)
                .font(.system(size: 14))
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    GeometryReader { full in
                        let exceeds = full.size.height > visible.size.height + 1

                        Color.clear
                            .onAppear { isTruncated = exceeds }
                            .onChange(of: exceeds) { isTruncated = $0 }
                    }
                )
                .hidden()
        }
    }
}
