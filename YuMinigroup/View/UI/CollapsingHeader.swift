import SwiftUI

let collapsingScrollCoordinateSpace = "collapsing-scroll"

struct CollapsingAppBarState {
    let isExpanded: Bool
    let setExpanded: (Bool) -> Void
}

struct CollapsingListScaffold<HeaderBG: View, Content: View>: View {
    let title: String
    let navigationIcon: NavigationIcon
    let onNavigationClick: () -> Void
    let showTabs: Bool
    let tabTitles: [String]
    @Binding var selectedTab: Int
    @Binding var collapseOffset: CGFloat
    let onTabSelected: (Int) -> Void
    let imageHeight: CGFloat
    let headerBackground: () -> HeaderBG
    let content: (_ headerHeight: CGFloat, _ appBarState: CollapsingAppBarState) -> Content

    @State private var ignoresNextExpansion = false
    @State private var scrollOffset: CGFloat = 0
    @State private var prevRawOffset: CGFloat = 0
    @State private var scrollObserver = CollapsingScrollObserver()

    private let toolbarHeight: CGFloat = 56
    private let tabHeight: CGFloat = 48

    init(
        title: String,
        navigationIcon: NavigationIcon,
        onNavigationClick: @escaping () -> Void,
        showTabs: Bool,
        tabTitles: [String],
        selectedTab: Binding<Int>,
        collapseOffset: Binding<CGFloat>,
        onTabSelected: @escaping (Int) -> Void,
        imageHeight: CGFloat = 256,
        @ViewBuilder headerBackground: @escaping () -> HeaderBG,
        content: @escaping (_ headerHeight: CGFloat, _ appBarState: CollapsingAppBarState) -> Content
    ) {
        self.title = title
        self.navigationIcon = navigationIcon
        self.onNavigationClick = onNavigationClick
        self.showTabs = showTabs
        self.tabTitles = tabTitles
        self._selectedTab = selectedTab
        self._collapseOffset = collapseOffset
        self.onTabSelected = onTabSelected
        self.imageHeight = imageHeight
        self.headerBackground = headerBackground
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            // .back 화면은 시스템 네비게이션 바가 툴바 자리를 맡고, 그 높이는 이미 topInset에 들어 있다.
            // 여기서 툴바 높이를 또 더하면 접혔을 때 네비게이션 바와 탭 사이에 그만큼 빈 공간이 남는다.
            let systemBarHeight = navigationIcon == .back ? toolbarHeight : 0
            let expandedHeight = topInset + imageHeight - systemBarHeight
            let collapsedHeight = topInset + toolbarHeight - systemBarHeight + (showTabs ? tabHeight : 0)
            let maxCollapse = max(0, expandedHeight - collapsedHeight)
            let currentOffset = min(max(collapseOffset, 0), maxCollapse)
            let headerHeight = expandedHeight - currentOffset
            let contentTopPadding = expandedHeight - max(currentOffset - scrollOffset, 0)
            let fraction = maxCollapse == 0 ? 1 : currentOffset / maxCollapse
            let appBarState = CollapsingAppBarState(
                isExpanded: currentOffset <= 0.5,
                setExpanded: { expanded in
                    collapseOffset = expanded ? 0 : maxCollapse
                }
            )

            ZStack(alignment: .top) {
                content(contentTopPadding, appBarState)
                    .environment(\.collapsingScrollObserver, scrollObserver)
                    .onPreferenceChange(ScrollOffsetPreferenceKey.self) { contentOffset in
                        guard !contentOffset.isNaN else { return }

                        // rawOffset: positive = scrolled up, negative = bouncing past top
                        let rawOffset = -contentOffset
                        let newScrollOffset = min(max(rawOffset, 0), maxCollapse)

                        if ignoresNextExpansion {
                            scrollOffset = newScrollOffset
                            prevRawOffset = rawOffset
                            ignoresNextExpansion = false
                            // Normalize collapseOffset from infinity to maxCollapse
                            if collapseOffset > maxCollapse {
                                collapseOffset = maxCollapse
                            }
                            return
                        }

                        let delta = newScrollOffset - scrollOffset
                        // Bounce delta: change in the bounce amount only (not mixed with scroll)
                        let bounceDelta = min(rawOffset, 0) - min(prevRawOffset, 0)

                        scrollOffset = newScrollOffset
                        prevRawOffset = rawOffset

                        if delta > 0 {
                            // Scrolled further up: collapse header by delta
                            collapseOffset = min(collapseOffset + delta, maxCollapse)
                        } else if rawOffset < 0 && bounceDelta < 0 {
                            // Bouncing past top and pulling harder: expand header
                            collapseOffset = max(min(collapseOffset, maxCollapse) + bounceDelta, 0)
                        }
                        // delta <= 0 and not bouncing: list scrolling down, header stays collapsed

                        scrollObserver.didScroll { scrollView in
                            snapHeader(scrollView, maxCollapse: maxCollapse)
                        }
                    }

                HeaderView(
                    title: title,
                    navigationIcon: navigationIcon,
                    onNavigationClick: onNavigationClick,
                    showTabs: showTabs,
                    tabTitles: tabTitles,
                    selectedTab: $selectedTab,
                    onTabSelected: onTabSelected,
                    headerHeight: headerHeight,
                    imageOpacity: 1 - fraction,
                    topInset: topInset,
                    headerBackground: headerBackground
                )
            }
            .ignoresSafeArea(edges: .top)
            .onChange(of: selectedTab) { _ in
                ignoresNextExpansion = true
                prevRawOffset = 0
            }
        }
    }

    // Android scrollFlags의 snap 대응 — 반쯤 접힌 채로 스크롤이 멈추면 가까운 쪽으로 마저 접거나 펼친다.
    private func snapHeader(_ scrollView: UIScrollView, maxCollapse: CGFloat) {
        let offset = collapseOffset

        if offset > 0.5 && offset < maxCollapse - 0.5 {
            let isCollapsing = offset >= maxCollapse / 2

            // 접을 때는 contentTopPadding이 함께 줄어 목록이 헤더를 따라 올라간다.
            withAnimation(.easeOut(duration: 0.2)) {
                collapseOffset = isCollapsing ? maxCollapse : 0
            }
            // 펼칠 때는 목록도 맨 위로 돌려야 펼쳐진 헤더에 첫 줄이 가리지 않는다.
            let topOffset = -scrollView.adjustedContentInset.top

            if !isCollapsing && scrollView.contentOffset.y > topOffset {
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: topOffset), animated: true)
            }
        }
    }
}

// SwiftUI ScrollView는 iOS 18 전까지 손을 뗐는지, 멈췄는지 알 수 없어 안쪽 UIScrollView의 상태를 본다.
final class CollapsingScrollObserver {
    weak var scrollView: UIScrollView?

    private var isUserScrolling = false
    private var settleWorkItem: DispatchWorkItem?

    // 사용자가 움직인 스크롤이 완전히 멈추면 onSettled를 한 번 부른다. 코드로 움직인 스크롤(scrollTo 등)은 무시한다.
    func didScroll(onSettled: @escaping (UIScrollView) -> Void) {
        if let scrollView = scrollView {
            isUserScrolling = isUserScrolling || CollapsingScrollObserver.isMoving(scrollView)
            if isUserScrolling {
                waitUntilSettled(onSettled)
            }
        }
    }

    private func waitUntilSettled(_ onSettled: @escaping (UIScrollView) -> Void) {
        let workItem = DispatchWorkItem { [weak self] in
            if let self = self, let scrollView = self.scrollView {
                // 손가락을 댄 채 멈춰 있는 동안은 뗄 때까지 기다린다.
                if CollapsingScrollObserver.isMoving(scrollView) {
                    self.waitUntilSettled(onSettled)
                } else {
                    self.isUserScrolling = false
                    onSettled(scrollView)
                }
            }
        }

        settleWorkItem?.cancel()
        settleWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: workItem)
    }

    private static func isMoving(_ scrollView: UIScrollView) -> Bool {
        return scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }
}

private struct CollapsingScrollObserverKey: EnvironmentKey {
    static let defaultValue: CollapsingScrollObserver? = nil
}

private extension EnvironmentValues {
    var collapsingScrollObserver: CollapsingScrollObserver? {
        get { self[CollapsingScrollObserverKey.self] }
        set { self[CollapsingScrollObserverKey.self] = newValue }
    }
}

// 스크롤 내용 안에 놓여, 자신을 담고 있는 UIScrollView를 찾아 알려준다.
private struct ScrollViewFinder: UIViewRepresentable {
    let observer: CollapsingScrollObserver?

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()

        view.isUserInteractionEnabled = false
        view.observer = observer
        return view
    }

    func updateUIView(_ uiView: FinderView, context: Context) {
        uiView.observer = observer
    }

    final class FinderView: UIView {
        weak var observer: CollapsingScrollObserver?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                var view = superview

                while let current = view, !(current is UIScrollView) {
                    view = current.superview
                }
                observer?.scrollView = view as? UIScrollView
            }
        }
    }
}

private struct HeaderView<HeaderBG: View>: View {
    let title: String
    let navigationIcon: NavigationIcon
    let onNavigationClick: () -> Void
    let showTabs: Bool
    let tabTitles: [String]
    @Binding var selectedTab: Int
    let onTabSelected: (Int) -> Void
    let headerHeight: CGFloat
    let imageOpacity: CGFloat
    let topInset: CGFloat
    let headerBackground: () -> HeaderBG

    var body: some View {
        ZStack(alignment: .top) {
            Color.accentColor
            headerBackground()
                .opacity(imageOpacity)

            VStack(spacing: 0) {
                Color.clear.frame(height: topInset)
                if navigationIcon == .menu {
                    AppToolbar(
                        title: title,
                        navigationIcon: navigationIcon,
                        onNavigationClick: onNavigationClick,
                        transparent: true
                    )
                }
                Spacer(minLength: 0)
                if showTabs {
                    HStack(spacing: 0) {
                        ForEach(tabTitles.indices, id: \.self) { index in
                            TabButton(title: tabTitles[index], isSelected: selectedTab == index) {
                                selectedTab = index
                                onTabSelected(index)
                            }
                        }
                    }
                    .frame(height: 48)
                }
            }
        }
        .frame(height: headerHeight)
        .clipped()
    }
}

private struct TabButton: View {
    let title: String
    let isSelected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 0) {
                Spacer()
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColorCompat(isSelected ? Color.white : Color.white.opacity(0.82))
                Spacer()
                Rectangle()
                    .fill(isSelected ? Color.black.opacity(0.7) : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = .nan

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if !next.isNaN {
            value = next
        }
    }
}

struct CollapsingHeaderSpacer: View {
    var isScrollTrackingEnabled = true

    @Environment(\.collapsingScrollObserver) private var scrollObserver

    var body: some View {
        Group {
            if isScrollTrackingEnabled {
                Color.clear
                    .frame(height: 0)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: ScrollOffsetPreferenceKey.self,
                                value: proxy.frame(in: .named(collapsingScrollCoordinateSpace)).minY
                            )
                        }
                    )
                    .background(ScrollViewFinder(observer: scrollObserver))
            } else {
                Color.clear
                    .frame(height: 0)
            }
        }
    }
}
