import SwiftUI

struct RefreshableLazyColumn<Row: View, EmptyContent: View>: View {
    let items: [String]
    let headerHeight: CGFloat
    let isScrollTrackingEnabled: Bool
    let onRefresh: () async -> Void
    let emptyContent: () -> EmptyContent
    let row: (String) -> Row

    var body: some View {
        ScrollView {
            CollapsingHeaderSpacer(
                isScrollTrackingEnabled: isScrollTrackingEnabled
            )
            LazyVStack(spacing: 0) {
                ForEach(items, id: \.self) { item in
                    row(item)
                }
            }
            .collapsingContentPadding(headerHeight)
            // 목록과 함께 스크롤되도록 스크롤 내용 안에 둔다.
            .overlay(
                emptyContent()
                    .padding(.top, headerHeight)
            )
        }
        .refreshable {
            await onRefresh()
        }
    }

    init(
        items: [String],
        headerHeight: CGFloat,
        isScrollTrackingEnabled: Bool = true,
        onRefresh: @escaping () async -> Void,
        @ViewBuilder emptyContent: @escaping () -> EmptyContent,
        @ViewBuilder content row: @escaping (String) -> Row
    ) {
        self.items = items
        self.headerHeight = headerHeight
        self.isScrollTrackingEnabled = isScrollTrackingEnabled
        self.onRefresh = onRefresh
        self.emptyContent = emptyContent
        self.row = row
    }
}
