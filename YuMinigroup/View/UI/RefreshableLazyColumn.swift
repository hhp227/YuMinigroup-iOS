import SwiftUI

struct RefreshableLazyColumn<Row: View>: View {
    let items: [String]
    let headerHeight: CGFloat
    let isRefreshEnabled: Bool
    let isScrollTrackingEnabled: Bool
    let onRefresh: () async -> Void
    let row: (String) -> Row

    var body: some View {
        content
            .refreshable {
                guard isRefreshEnabled else { return }
                await onRefresh()
            }
    }

    private var content: some View {
        ScrollView {
            CollapsingHeaderSpacer(
                isScrollTrackingEnabled: isScrollTrackingEnabled
            )
            LazyVStack(spacing: 0) {
                ForEach(items, id: \.self) { item in
                    row(item)
                }
            }
            .padding(.top, headerHeight)
        }
        .coordinateSpace(name: collapsingScrollCoordinateSpace)
    }

    init(
        items: [String],
        headerHeight: CGFloat,
        isRefreshEnabled: Bool,
        isScrollTrackingEnabled: Bool = true,
        onRefresh: @escaping () async -> Void,
        @ViewBuilder content row: @escaping (String) -> Row
    ) {
        self.items = items
        self.headerHeight = headerHeight
        self.isRefreshEnabled = isRefreshEnabled
        self.isScrollTrackingEnabled = isScrollTrackingEnabled
        self.onRefresh = onRefresh
        self.row = row
    }
}
