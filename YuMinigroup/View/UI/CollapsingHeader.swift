import SwiftUI

// 접히는 헤더의 상태. 헤더가 접힌 정도는 활성 탭의 스크롤 위치에서 바로 계산한다(맨 위 = 펼침, maxCollapse 이상 = 접힘).
// 목록과 헤더가 늘 같은 만큼 움직이므로 어긋나지 않는다.
//
// 스크롤하는 동안 매 프레임 바뀌므로 헤더처럼 꼭 필요한 뷰만 @ObservedObject로 관찰한다.
// 화면 전체가 관찰하면 탭 내용까지 매 프레임 다시 그려져 스크롤이 버벅인다.
final class CollapsingHeaderState: ObservableObject {
    static let toolbarHeight = AppToolbar.height
    static let tabHeight: CGFloat = 48

    let imageHeight: CGFloat
    let showTabs: Bool

    @Published private(set) var offset: CGFloat = 0

    private weak var scrollView: UIScrollView?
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

    // 활성 탭의 스크롤 뷰를 따라간다. 뷰 갱신 중에 불리므로 offset은 여기서 바로 바꾸지 않는다.
    fileprivate func attach(_ newScrollView: UIScrollView) {
        if newScrollView !== scrollView {
            settleWorkItem?.cancel()
            isUserScrolling = false
            scrollView = newScrollView

            // 헤더가 접힌 채 탭을 바꾸면 새 탭의 목록도 접힌 헤더 바로 아래에서 시작하게 맞춘다.
            if newScrollView.contentOffset.y < offset {
                newScrollView.setContentOffset(CGPoint(x: newScrollView.contentOffset.x, y: offset), animated: false)
            }
            observation = newScrollView.observe(\.contentOffset) { [weak self] scrollView, _ in
                self?.didScroll(scrollView)
            }
            DispatchQueue.main.async { [weak self, weak newScrollView] in
                if let self = self, let newScrollView = newScrollView, newScrollView === self.scrollView {
                    self.updateOffset(newScrollView)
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

    private static func isMoving(_ scrollView: UIScrollView) -> Bool {
        return scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }
}

struct CollapsingListScaffold<HeaderBG: View, Content: View>: View {
    let title: String
    let navigationIcon: NavigationIcon
    let onNavigationClick: () -> Void
    let tabTitles: [String]
    @Binding var selectedTab: Int
    let state: CollapsingHeaderState // 관찰하지 않는다 — 스크롤마다 content를 다시 그리지 않기 위해서다.
    let headerBackground: () -> HeaderBG
    let content: (_ headerHeight: CGFloat) -> Content

    init(
        title: String,
        navigationIcon: NavigationIcon,
        onNavigationClick: @escaping () -> Void,
        tabTitles: [String],
        selectedTab: Binding<Int>,
        state: CollapsingHeaderState,
        @ViewBuilder headerBackground: @escaping () -> HeaderBG,
        @ViewBuilder content: @escaping (_ headerHeight: CGFloat) -> Content
    ) {
        self.title = title
        self.navigationIcon = navigationIcon
        self.onNavigationClick = onNavigationClick
        self.tabTitles = tabTitles
        self._selectedTab = selectedTab
        self.state = state
        self.headerBackground = headerBackground
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            // .back 화면은 시스템 네비게이션 바가 툴바 자리를 맡고, 그 높이는 이미 topInset에 들어 있다.
            // 여기서 툴바 높이를 또 더하면 접혔을 때 네비게이션 바와 탭 사이에 그만큼 빈 공간이 남는다.
            let systemBarHeight = navigationIcon == .back ? CollapsingHeaderState.toolbarHeight : 0
            let expandedHeight = topInset + state.imageHeight - systemBarHeight

            ZStack(alignment: .top) {
                content(expandedHeight)
                    .environment(\.collapsingHeaderState, state)
                    .environment(\.collapsingMinContentHeight, proxy.size.height + topInset + state.maxCollapse)

                HeaderView(
                    state: state,
                    title: title,
                    navigationIcon: navigationIcon,
                    onNavigationClick: onNavigationClick,
                    tabTitles: tabTitles,
                    selectedTab: $selectedTab,
                    expandedHeight: expandedHeight,
                    topInset: topInset,
                    headerBackground: headerBackground
                )
            }
            .ignoresSafeArea(edges: .top)
        }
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

// 스크롤 내용 안에 놓여, 활성 탭일 때 자신을 담고 있는 UIScrollView를 찾아 알려준다.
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
            if isActive && window != nil {
                var view = superview

                while let current = view, !(current is UIScrollView) {
                    view = current.superview
                }
                if let scrollView = view as? UIScrollView {
                    state?.attach(scrollView)
                }
            }
        }
    }
}

private struct HeaderView<HeaderBG: View>: View {
    @ObservedObject var state: CollapsingHeaderState
    let title: String
    let navigationIcon: NavigationIcon
    let onNavigationClick: () -> Void
    let tabTitles: [String]
    @Binding var selectedTab: Int
    let expandedHeight: CGFloat
    let topInset: CGFloat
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
