import SwiftUI
import UIKit

extension View {
    @ViewBuilder
    func navigationBarHiddenCompat() -> some View {
        if #available(iOS 16.0, *) {
            toolbar(.hidden, for: .navigationBar)
        } else {
            navigationBarHidden(true)
        }
    }

    func foregroundColorCompat(_ color: Color) -> some View {
        foregroundColor(color)
    }

    func navigationBarTintColorCompat(_ color: UIColor) -> some View {
        background(NavigationBarTintColorView(color: color))
    }

    func navigationBarBackgroundColorCompat(_ color: UIColor) -> some View {
        background(NavigationBarBackgroundColorView(color: color))
    }
}

// 뷰가 갱신될 때 아직 네비게이션 컨트롤러에 붙기 전일 수 있어, 화면이 나타날 때도 한 번 더 적용한다.
private final class NavigationBarStyleController: UIViewController {
    var applyStyle: ((UINavigationBar) -> Void)? {
        didSet {
            applyIfPossible()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyIfPossible()
    }

    private func applyIfPossible() {
        if let navigationBar = navigationController?.navigationBar {
            applyStyle?(navigationBar)
        }
    }
}

private struct NavigationBarTintColorView: UIViewControllerRepresentable {
    let color: UIColor

    func makeUIViewController(context: Context) -> NavigationBarStyleController {
        NavigationBarStyleController()
    }

    func updateUIViewController(_ uiViewController: NavigationBarStyleController, context: Context) {
        let color = self.color

        uiViewController.applyStyle = { navigationBar in
            navigationBar.tintColor = color
        }
    }
}

private struct NavigationBarBackgroundColorView: UIViewControllerRepresentable {
    let color: UIColor

    func makeUIViewController(context: Context) -> NavigationBarStyleController {
        NavigationBarStyleController()
    }

    func updateUIViewController(_ uiViewController: NavigationBarStyleController, context: Context) {
        let appearance = UINavigationBarAppearance()

        if color.cgColor.alpha == 0 {
            appearance.configureWithTransparentBackground()
        } else {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = color
            appearance.shadowColor = .clear // 바로 아래 붙는 탭 바와의 사이에 경계선이 보이지 않게 한다
        }
        uiViewController.applyStyle = { navigationBar in
            navigationBar.standardAppearance = appearance
            navigationBar.scrollEdgeAppearance = appearance
            navigationBar.compactAppearance = appearance
        }
    }
}
