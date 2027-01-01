import SwiftUI

// 접히는 헤더의 상태. 헤더가 접힌 정도는 활성 탭의 스크롤 위치에서 바로 계산한다(맨 위 = 펼침, maxCollapse 이상 = 접힘).
// 목록과 헤더가 늘 같은 만큼 움직이므로 어긋나지 않는다.
//
// 스크롤하는 동안 매 프레임 바뀌므로 헤더처럼 꼭 필요한 뷰만 @ObservedObject로 관찰한다.
// 화면 전체가 관찰하면 탭 내용까지 매 프레임 다시 그려져 스크롤이 버벅인다.
final class CollapsingHeaderState: ObservableObject {
    static let toolbarHeight: CGFloat = 44 // 시스템 네비게이션 바 높이
    static let tabHeight: CGFloat = 48

    let imageHeight: CGFloat
    let showTabs: Bool

    @Published private(set) var offset: CGFloat = 0

    private weak var scrollView: UIScrollView?
    private let tabScrollViews = NSHashTable<UIScrollView>.weakObjects()
    private var observation: NSKeyValueObservation?
    private var isUserScrolling = false
    private var settleWorkItem: DispatchWorkItem?

    var maxCollapse: CGFloat {
        max(0, imageHeight - CollapsingHeaderState.toolbarHeight - (showTabs ? CollapsingHeaderState.tabHeight : 0))
    }

    init(imageHeight: CGFloat, showTabs: Bool) {
        self.imageHeight = imageHeight
        self.showTabs = showTabs
    }

    // 목록을 맨 위로 돌려 헤더를 펼친다(Android appbarLayoutExpand 대응).
    func expand() {
        if let scrollView = scrollView {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: 0), animated: false)
        }
    }

    fileprivate func register(_ newScrollView: UIScrollView) {
        tabScrollViews.add(newScrollView)
    }

    // 옆 탭이 보이기 시작할 때 부른다. 다른 탭의 목록도 지금 헤더 바로 아래에서 시작하게 맞춘다.
    fileprivate func alignInactiveTabs() {
        tabScrollViews.allObjects.filter { $0 !== scrollView }.forEach(align)
    }

    // 헤더가 접히는 구간 안에 있는 목록만 옮긴다. 더 내려가 있는 목록은 보던 위치를 지킨다.
    private func align(_ scrollView: UIScrollView) {
        let y = scrollView.contentOffset.y
        let isRefreshing = y < 0 && offset == 0

        if y <= maxCollapse && y != offset && !isRefreshing {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offset), animated: false)
        }
    }

    // 활성 탭의 스크롤 뷰를 따라간다. 뷰 갱신 중에 불리므로 offset은 여기서 바로 바꾸지 않는다.
    fileprivate func attach(_ newScrollView: UIScrollView) {
        if newScrollView !== scrollView {
            settleWorkItem?.cancel()
            isUserScrolling = false
            scrollView = newScrollView

            align(newScrollView)
            observation = newScrollView.observe(\.contentOffset) { [weak self] scrollView, _ in
                self?.didScroll(scrollView)
            }
            DispatchQueue.main.async { [weak self, weak newScrollView] in
                if let self = self, let newScrollView = newScrollView, newScrollView === self.scrollView {
                    // 새 탭의 목록이 중간에 있으면 헤더를 접는다.
                    withAnimation(.easeOut(duration: 0.2)) {
                        self.updateOffset(newScrollView)
                    }
                    if !CollapsingHeaderState.isMoving(newScrollView) {
                        self.snap(newScrollView)
                    }
                }
            }
        }
    }

    private func didScroll(_ scrollView: UIScrollView) {
        updateOffset(scrollView)
        // 코드로 움직인 스크롤(scrollTo 등)은 스냅하지 않는다.
        isUserScrolling = isUserScrolling || CollapsingHeaderState.isMoving(scrollView)
        if isUserScrolling {
            waitUntilSettled()
        }
    }

    private func updateOffset(_ scrollView: UIScrollView) {
        let newOffset = min(max(scrollView.contentOffset.y, 0), maxCollapse)

        if newOffset != offset {
            offset = newOffset
        }
    }

    // SwiftUI ScrollView는 iOS 18 전까지 손을 뗐는지, 멈췄는지 알 수 없어 UIScrollView의 상태를 본다.
    private func waitUntilSettled() {
        let workItem = DispatchWorkItem { [weak self] in
            if let self = self, let scrollView = self.scrollView {
                // 손가락을 댄 채 멈춰 있는 동안은 뗄 때까지 기다린다.
                if CollapsingHeaderState.isMoving(scrollView) {
                    self.waitUntilSettled()
                } else {
                    self.isUserScrolling = false
                    self.snap(scrollView)
                }
            }
        }

        settleWorkItem?.cancel()
        settleWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: workItem)
    }

    // Android scrollFlags의 snap 대응 — 반쯤 접힌 채로 멈추면 가까운 쪽으로 목록을 마저 움직인다. 헤더는 따라온다.
    private func snap(_ scrollView: UIScrollView) {
        let y = scrollView.contentOffset.y

        if y > 0.5 && y < maxCollapse - 0.5 {
            let targetY = y >= maxCollapse / 2 ? maxCollapse : 0

            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: true)
        }
    }

    fileprivate static func isMoving(_ scrollView: UIScrollView) -> Bool {
        return scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }
}

struct CollapsingListScaffold<HeaderBG: View, Content: View>: View {
    let tabTitles: [String]
    @Binding var selectedTab: Int
    let state: CollapsingHeaderState // 관찰하지 않는다 — 스크롤마다 content를 다시 그리지 않기 위해서다.
    let headerBackground: () -> HeaderBG
    let content: (_ headerHeight: CGFloat) -> Content

    init(
        tabTitles: [String],
        selectedTab: Binding<Int>,
        state: CollapsingHeaderState,
        @ViewBuilder headerBackground: @escaping () -> HeaderBG,
        @ViewBuilder content: @escaping (_ headerHeight: CGFloat) -> Content
    ) {
        self.tabTitles = tabTitles
        self._selectedTab = selectedTab
        self.state = state
        self.headerBackground = headerBackground
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            // 시스템 네비게이션 바 높이는 이미 topInset에 들어 있다. 또 더하면 접혔을 때 바와 탭 사이에 빈 공간이 남는다.
            let expandedHeight = topInset + state.imageHeight - CollapsingHeaderState.toolbarHeight

            ZStack(alignment: .top) {
                content(expandedHeight)
                    .environment(\.collapsingHeaderState, state)
                    .environment(\.collapsingMinContentHeight, proxy.size.height + topInset + state.maxCollapse)

                HeaderView(
                    state: state,
                    tabTitles: tabTitles,
                    selectedTab: $selectedTab,
                    expandedHeight: expandedHeight,
                    headerBackground: headerBackground
                )
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(CollapsingNavigationBarStyle(state: state))
    }
}

private struct CollapsingHeaderStateKey: EnvironmentKey {
    static let defaultValue: CollapsingHeaderState? = nil
}

private struct CollapsingMinContentHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var collapsingHeaderState: CollapsingHeaderState? {
        get { self[CollapsingHeaderStateKey.self] }
        set { self[CollapsingHeaderStateKey.self] = newValue }
    }

    var collapsingMinContentHeight: CGFloat {
        get { self[CollapsingMinContentHeightKey.self] }
        set { self[CollapsingMinContentHeightKey.self] = newValue }
    }
}

extension View {
    // 스크롤 내용을 헤더 아래에서 시작하게 한다. 내용이 짧아도 헤더가 끝까지 접힐 만큼은 스크롤되도록 최소 높이를 준다.
    func collapsingContentPadding(_ headerHeight: CGFloat) -> some View {
        modifier(CollapsingContentPadding(headerHeight: headerHeight))
    }
}

private struct CollapsingContentPadding: ViewModifier {
    let headerHeight: CGFloat

    @Environment(\.collapsingMinContentHeight) private var minContentHeight

    func body(content: Content) -> some View {
        content
            .padding(.top, headerHeight)
            .frame(maxWidth: .infinity, minHeight: minContentHeight, alignment: .top)
    }
}

// Android ViewPager 대응 — 탭 내용을 가로로 늘어놓고 좌우로 밀어 넘긴다. CollapsingListScaffold의 content 안에서 쓴다.
// 이 배포 타깃(iOS 15)의 SwiftUI ScrollView에는 페이지 단위로 멈추는 기능이 없어 안쪽 UIScrollView를 설정해 쓴다.
// 세로 스크롤과 겹칠 때 어느 쪽으로 밀었는지는 UIKit이 가려 준다.
struct CollapsingTabPager<Page: View>: View {
    let pageCount: Int
    @Binding var selectedPage: Int
    @ViewBuilder let page: (Int) -> Page

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let pageWidth = proxy.size.width + insets.leading + insets.trailing

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        page(index)
                            // 가로 스크롤은 화면 끝까지 채우고(폭이 페이지 폭과 같아야 한다), 안전 영역은 각 탭에 돌려준다.
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                Color.clear.frame(height: insets.bottom)
                            }
                            .safeAreaInset(edge: .leading, spacing: 0) {
                                Color.clear.frame(width: insets.leading)
                            }
                            .safeAreaInset(edge: .trailing, spacing: 0) {
                                Color.clear.frame(width: insets.trailing)
                            }
                            .frame(width: pageWidth, height: proxy.size.height + insets.bottom)
                            .accessibilityHidden(index != selectedPage)
                    }
                }
                .background(PagerScrollController(selectedPage: $selectedPage, pageWidth: pageWidth))
            }
            .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
    }
}

// 가로 스크롤 내용 안에 놓여, 자신을 담고 있는 UIScrollView를 페이지 단위로 넘기고 선택된 탭과 맞춘다.
private struct PagerScrollController: UIViewRepresentable {
    @Binding var selectedPage: Int
    let pageWidth: CGFloat

    @Environment(\.collapsingHeaderState) private var headerState

    func makeUIView(context: Context) -> PagerView {
        let view = PagerView()

        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: PagerView, context: Context) {
        uiView.headerState = headerState
        uiView.onPageChange = { selectedPage = $0 }
        uiView.update(page: selectedPage, pageWidth: pageWidth)
    }

    final class PagerView: UIView {
        weak var headerState: CollapsingHeaderState?
        var onPageChange: ((Int) -> Void)?

        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var page = 0
        private var pageWidth: CGFloat = 0
        private var isPaging = false
        private var settleWorkItem: DispatchWorkItem?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        // 탭 버튼을 누르면 page가, 화면 크기가 바뀌면 pageWidth가 달라진다. 밀어서 넘긴 경우에는 page가 이미 같다.
        func update(page: Int, pageWidth: CGFloat) {
            let isPageChanged = page != self.page
            let isWidthChanged = pageWidth != self.pageWidth

            self.page = page
            self.pageWidth = pageWidth
            attachIfNeeded()
            scrollView?.isPagingEnabled = true
            if isPageChanged || isWidthChanged {
                settleWorkItem?.cancel()
                isPaging = false
                headerState?.alignInactiveTabs()
                scrollToPage(animated: !isWidthChanged)
                if isWidthChanged {
                    // 화면을 돌리면 내용 크기가 나중에 정해지므로 배치가 끝난 뒤 한 번 더 맞춘다.
                    DispatchQueue.main.async { [weak self] in
                        self?.scrollToPage(animated: false)
                    }
                }
            }
        }

        private func attachIfNeeded() {
            if window != nil, scrollView == nil, let newScrollView = enclosingScrollView {
                scrollView = newScrollView
                newScrollView.isPagingEnabled = true
                newScrollView.scrollsToTop = false // 상태바 탭은 안쪽 세로 스크롤이 받는다
                observation = newScrollView.observe(\.contentOffset) { [weak self] scrollView, _ in
                    self?.didScroll(scrollView)
                }
            }
        }

        private func scrollToPage(animated: Bool) {
            scrollView?.setContentOffset(CGPoint(x: CGFloat(page) * pageWidth, y: 0), animated: animated)
        }

        // 코드로 움직인 스크롤은 지나가는 탭을 선택하지 않도록 무시한다.
        private func didScroll(_ scrollView: UIScrollView) {
            if CollapsingHeaderState.isMoving(scrollView) {
                if !isPaging {
                    isPaging = true
                    headerState?.alignInactiveTabs()
                }
                // 손을 떼면 멈추기를 기다리지 않고 넘어갈 탭을 바로 선택한다.
                if !scrollView.isTracking {
                    selectNearestPage(scrollView)
                }
                waitUntilSettled()
            }
        }

        private func waitUntilSettled() {
            let workItem = DispatchWorkItem { [weak self] in
                if let self = self, let scrollView = self.scrollView {
                    if CollapsingHeaderState.isMoving(scrollView) {
                        self.waitUntilSettled()
                    } else {
                        self.isPaging = false
                        self.selectNearestPage(scrollView)
                    }
                }
            }

            settleWorkItem?.cancel()
            settleWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: workItem)
        }

        private func selectNearestPage(_ scrollView: UIScrollView) {
            if pageWidth > 0 {
                let lastPage = max(0, Int((scrollView.contentSize.width / pageWidth).rounded()) - 1)
                let nearestPage = min(max(Int((scrollView.contentOffset.x / pageWidth).rounded()), 0), lastPage)

                if nearestPage != page {
                    page = nearestPage
                    onPageChange?(nearestPage)
                }
            }
        }
    }
}

private extension UIView {
    var enclosingScrollView: UIScrollView? {
        var view = superview

        while let current = view, !(current is UIScrollView) {
            view = current.superview
        }
        return view as? UIScrollView
    }
}

// 스크롤 내용 안에 놓여 자신을 담고 있는 UIScrollView를 등록하고, 활성 탭이면 헤더가 따라가게 한다.
private struct ScrollViewFinder: UIViewRepresentable {
    let state: CollapsingHeaderState?
    let isActive: Bool

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()

        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: FinderView, context: Context) {
        uiView.state = state
        uiView.isActive = isActive
        uiView.attachIfNeeded()
    }

    final class FinderView: UIView {
        weak var state: CollapsingHeaderState?
        var isActive = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            if window != nil, let scrollView = enclosingScrollView {
                state?.register(scrollView)
                if isActive {
                    state?.attach(scrollView)
                }
            }
        }
    }
}

// 헤더가 펼쳐져 있으면 상단 바를 투명하게 하고, 다 접히면 칠한다. 접힘 여부가 바뀔 때만 다시 그린다.
private struct CollapsingNavigationBarStyle: View {
    let state: CollapsingHeaderState

    @State private var isCollapsed = false

    var body: some View {
        Color.clear
            .navigationBarTransparent(!isCollapsed)
            .onReceive(state.$offset) { offset in
                let newValue = offset >= state.maxCollapse

                if newValue != isCollapsed {
                    isCollapsed = newValue
                }
            }
    }
}

private struct HeaderView<HeaderBG: View>: View {
    @ObservedObject var state: CollapsingHeaderState
    let tabTitles: [String]
    @Binding var selectedTab: Int
    let expandedHeight: CGFloat
    let headerBackground: () -> HeaderBG

    private var imageOpacity: Double {
        state.maxCollapse == 0 ? 0 : Double(1 - state.offset / state.maxCollapse)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.accentColor
            headerBackground()
                .opacity(imageOpacity)

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if state.showTabs {
                    HStack(spacing: 0) {
                        ForEach(tabTitles.indices, id: \.self) { index in
                            TabButton(title: tabTitles[index], isSelected: selectedTab == index) {
                                selectedTab = index
                            }
                        }
                    }
                    .frame(height: CollapsingHeaderState.tabHeight)
                }
            }
        }
        .frame(height: expandedHeight - state.offset)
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

// 스크롤 내용의 맨 위에 둔다. 탭 화면은 활성 탭만 isScrollTrackingEnabled를 true로 준다.
struct CollapsingHeaderSpacer: View {
    var isScrollTrackingEnabled = true

    @Environment(\.collapsingHeaderState) private var state

    var body: some View {
        Color.clear
            .frame(height: 0)
            .background(ScrollViewFinder(state: state, isActive: isScrollTrackingEnabled))
    }
}
