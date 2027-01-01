import SwiftUI

// 모든 화면이 시스템 네비게이션 바를 쓴다. 색은 앱 전체에서 같으므로 여기서 한 번만 정한다.
@MainActor
enum NavigationBarStyle {
    static let opaque: UINavigationBarAppearance = {
        let appearance = UINavigationBarAppearance()

        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Color.accentColor)
        appearance.shadowColor = .clear // 바로 아래 붙는 탭 바와의 사이에 경계선이 보이지 않게 한다
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        return appearance
    }()

    // 펼쳐진 헤더 위에 겹칠 때 쓴다.
    static let transparent: UINavigationBarAppearance = {
        let appearance = UINavigationBarAppearance()

        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        return appearance
    }()

    // 앱을 시작할 때 한 번 부른다.
    static func configure() {
        apply(opaque, to: UINavigationBar.appearance())
        UINavigationBar.appearance().tintColor = .white
    }

    static func apply(_ appearance: UINavigationBarAppearance, to navigationBar: UINavigationBar) {
        navigationBar.standardAppearance = appearance
        navigationBar.scrollEdgeAppearance = appearance
        navigationBar.compactAppearance = appearance
    }
}

extension View {
    // 드로어 메뉴로 여는 화면의 상단 바 — 가운데 제목과 드로어를 여는 메뉴 버튼
    func drawerToolbar(title: String, onMenuClick: @escaping () -> Void) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onMenuClick) {
                        Image(systemName: "line.3.horizontal")
                    }
                    .toolbarItemStyle()
                    .accessibilityLabel("메뉴")
                }
            }
    }

    // SwiftUI 버튼은 바의 tintColor 대신 강조색을 따를 수 있다. 바 배경과 같은 색이라 묻히므로 흰색을 직접 지정한다.
    // 비활성 표시가 되도록 .disabled보다 먼저 붙인다.
    func toolbarItemStyle() -> some View {
        modifier(ToolbarItemStyle())
    }

    // 이 화면에서만 네비게이션 바를 투명하게 한다. 화면을 벗어나면 기본 스타일로 되돌린다.
    func navigationBarTransparent(_ isTransparent: Bool) -> some View {
        background(NavigationBarTransparencyView(isTransparent: isTransparent))
    }
}

private struct ToolbarItemStyle: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundColor(.white.opacity(isEnabled ? 1 : 0.5))
    }
}

private struct NavigationBarTransparencyView: UIViewControllerRepresentable {
    let isTransparent: Bool

    func makeUIViewController(context: Context) -> NavigationBarTransparencyController {
        NavigationBarTransparencyController()
    }

    func updateUIViewController(_ uiViewController: NavigationBarTransparencyController, context: Context) {
        uiViewController.isTransparent = isTransparent
    }
}

// 네비게이션 바는 스택의 모든 화면이 함께 쓰므로, 이 화면이 보이는 동안에만 바꾼다.
private final class NavigationBarTransparencyController: UIViewController {
    var isTransparent = false {
        didSet {
            if !isCovered {
                applyStyle()
            }
        }
    }

    private var isCovered = false

    private weak var styledNavigationBar: UINavigationBar?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isCovered = false
        applyStyle()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isCovered = true
        if let navigationBar = styledNavigationBar {
            NavigationBarStyle.apply(NavigationBarStyle.opaque, to: navigationBar)
        }
    }

    private func applyStyle() {
        if let navigationBar = navigationController?.navigationBar {
            styledNavigationBar = navigationBar
            NavigationBarStyle.apply(isTransparent ? NavigationBarStyle.transparent : NavigationBarStyle.opaque, to: navigationBar)
        }
    }
}
