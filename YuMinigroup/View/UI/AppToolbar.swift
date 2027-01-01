import SwiftUI

enum NavigationIcon {
    case menu
    case back
}

struct AppToolbar: View {
    static let height: CGFloat = 44 // iOS 기본 네비게이션 바 높이

    let title: String
    let navigationIcon: NavigationIcon
    let onNavigationClick: () -> Void
    var transparent = false
    var trailing: AnyView?

    var body: some View {
        HStack(spacing: 0) {
            if navigationIcon == .menu {
                Button(action: buttonAction) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 56, height: AppToolbar.height)
                        .foregroundColorCompat(Color.white)
                }

                Text(title)
                    .font(.title3.weight(.medium))
                    .lineLimit(1)
                    .foregroundColorCompat(Color.white)
            } else {
                Color.clear
                    .frame(width: 56, height: AppToolbar.height)
            }

            Spacer()

            trailing
        }
        .frame(height: AppToolbar.height)
        .background(transparent ? Color.clear : Color.accentColor)
    }

    private func buttonAction() {
        onNavigationClick()
    }
}
