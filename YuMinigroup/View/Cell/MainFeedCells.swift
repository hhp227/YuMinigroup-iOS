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
                    .lineLimit(2)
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

// 카드 페이저의 좌표 계산 — Android setupGroupPager의 padding 120px / pageMargin 30px / PageTransformer 대응 (px → pt)
struct CardPagerLayout: Equatable {
    static let height: CGFloat = RecommendedGroupCell.height + verticalMargin * 2

    static let verticalMargin: CGFloat = 10

    static let spacing: CGFloat = 10

    // 화면 폭에서 카드가 차지하는 비율 — Android의 좌우 padding 120px을 폭 720px 기기에서 본 비율(480/720)
    static let cardWidthRatio: CGFloat = 2 / 3

    // 첫 카드의 왼쪽과 마지막 카드의 오른쪽 여백 — 가입중인 그룹/새로운 소식 섹션의 좌우 여백(14)과 줄을 맞춘다
    static let edgeInset: CGFloat = 14

    // 가운데 카드의 왼쪽 여백 (120px - 75px)
    static let middleInset: CGFloat = 15

    let count: Int
    let width: CGFloat

    var cardWidth: CGFloat {
        return floor(width * CardPagerLayout.cardWidthRatio)
    }

    var contentWidth: CGFloat {
        return CardPagerLayout.edgeInset * 2 + CGFloat(count) * cardWidth + CGFloat(max(0, count - 1)) * CardPagerLayout.spacing
    }

    // 첫 카드는 왼쪽 끝, 마지막 카드는 오른쪽 끝에 붙고 가운데 카드는 앞 카드가 살짝 보이는 자리에 멈춘다.
    func offsetX(forPage page: Int) -> CGFloat {
        if page <= 0 {
            return 0
        } else if page >= count - 1 {
            return max(0, contentWidth - width)
        } else {
            return CGFloat(page) * (cardWidth + CardPagerLayout.spacing) + CardPagerLayout.edgeInset - CardPagerLayout.middleInset
        }
    }

    func nearestPage(to targetX: CGFloat) -> Int {
        return (0..<count).min { abs(offsetX(forPage: $0) - targetX) < abs(offsetX(forPage: $1) - targetX) } ?? 0
    }
}

// SwiftUI ScrollView는 iOS 17부터 멈출 위치를 정할 수 있어, 스크롤만 UIScrollView에 맡기고 카드는 SwiftUI로 그린다.
struct CardPager<Cards: View>: UIViewRepresentable {
    private let ids: [AnyHashable]
    private let layout: CardPagerLayout
    private let cards: Cards

    init(ids: [AnyHashable], width: CGFloat, @ViewBuilder cards: (CGFloat) -> Cards) {
        let layout = CardPagerLayout(count: ids.count, width: width)

        self.ids = ids
        self.layout = layout
        self.cards = cards(layout.cardWidth)
    }

    func makeCoordinator() -> Coordinator {
        return Coordinator(content: CardPagerContent(cards: cards), layout: layout)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()

        scrollView.showsHorizontalScrollIndicator = false
        scrollView.backgroundColor = .clear
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.scrollsToTop = false // 상태바 탭은 바깥 세로 스크롤이 받는다
        scrollView.delegate = context.coordinator
        context.coordinator.hostingController.view.backgroundColor = .clear
        scrollView.addSubview(context.coordinator.hostingController.view)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        let coordinator = context.coordinator
        let isSameCards = coordinator.ids == ids
        let isSameLayout = coordinator.layout == layout

        coordinator.hostingController.rootView = CardPagerContent(cards: cards)
        // 카드와 폭이 그대로면 보던 위치에 머문다. 카드가 바뀌면 처음으로, 폭만 바뀌면(회전) 보던 카드로 맞춘다.
        guard !(isSameCards && isSameLayout) else {
            return
        }
        let contentSize = CGSize(width: layout.contentWidth, height: CardPagerLayout.height)

        coordinator.ids = ids
        coordinator.layout = layout
        if !isSameCards {
            coordinator.page = 0
        }
        coordinator.hostingController.view.frame = CGRect(origin: .zero, size: contentSize)
        scrollView.contentSize = contentSize
        scrollView.setContentOffset(CGPoint(x: layout.offsetX(forPage: coordinator.page), y: 0), animated: false)
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        let hostingController: UIHostingController<CardPagerContent<Cards>>

        var ids = [AnyHashable]()
        var layout: CardPagerLayout
        var page = 0

        init(content: CardPagerContent<Cards>, layout: CardPagerLayout) {
            self.hostingController = UIHostingController(rootView: content)
            self.layout = layout
        }

        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            page = layout.nearestPage(to: targetContentOffset.pointee.x)
            targetContentOffset.pointee.x = layout.offsetX(forPage: page)
        }
    }
}

struct CardPagerContent<Cards: View>: View {
    let cards: Cards

    var body: some View {
        HStack(spacing: CardPagerLayout.spacing) {
            cards
        }
        .padding(.horizontal, CardPagerLayout.edgeInset)
        .padding(.vertical, CardPagerLayout.verticalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 화면 가장자리에 걸칠 때 호스팅 뷰가 safe area만큼 카드를 밀지 않도록 한다.
        .ignoresSafeArea()
    }
}
