import SwiftUI

// Android 채팅·댓글 입력바의 cv_btn_send(CardView, cornerRadius 2dp, elevation 3dp) 대응.
// 비어 있으면 흰 배경 + 회색 글자, 보낼 내용이 있으면 colorAccent 배경 + 흰 글자.
struct SendButton: View {
    // 입력바 여백(5) 안에 버튼이 꽉 차는 높이 (Android: 글자 + 위아래 padding 10dp)
    static let height: CGFloat = 39

    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button("전송", action: action)
            .buttonStyle(SendButtonStyle(isActive: isActive))
    }
}

private struct SendButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(isActive ? .white : .inputBarGray)
            .padding(.horizontal, 10)
            .frame(height: SendButton.height)
            .background(
                RoundedRectangle(cornerRadius: 2)
                    .fill(isActive ? Color.sendButtonActive : Color(uiColor: .secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.24), radius: 2, y: 1.5)
            )
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// 입력바 위의 1px 구분선(darker_gray) 대응
struct InputBarDivider: View {
    var body: some View {
        Color.inputBarGray
            .frame(height: 1 / UIScreen.main.scale)
    }
}

extension View {
    // 맨 아래에 입력바가 있는 화면 전체에 붙인다. SwiftUI의 자동 키보드 회피를 끄고, 키보드와 겹치는 만큼만 아래를 비워
    // 상단 바는 그대로 두고 입력바만 올린다(KnuMiniGroup-iOS ArticleViewController와 같은 방식).
    func keyboardAvoidingInputBar() -> some View {
        modifier(KeyboardAvoidingInputBar())
    }
}

private struct KeyboardAvoidingInputBar: ViewModifier {
    @State private var keyboardTop = CGFloat.infinity // 키보드가 없으면 겹치지 않는다

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            content
                .padding(.bottom, max(0, proxy.frame(in: .global).maxY - keyboardTop))
        }
        .ignoresSafeArea(.keyboard)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                // iPad에서 떠 있거나 나뉜 키보드는 화면 아래에 붙어 있지 않으므로 피하지 않는다
                let isDocked = frame.height > 0 && frame.maxY >= UIScreen.main.bounds.height

                update(keyboardTop: isDocked ? frame.minY : .infinity, notification: notification)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { notification in
            update(keyboardTop: .infinity, notification: notification)
        }
    }

    private func update(keyboardTop: CGFloat, notification: Notification) {
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25

        withAnimation(.easeOut(duration: duration)) {
            self.keyboardTop = keyboardTop
        }
    }
}

private extension Color {
    static let sendButtonActive = Color(red: 255 / 255, green: 64 / 255, blue: 129 / 255) // Android colorAccent #FF4081
    static let inputBarGray = Color(red: 170 / 255, green: 170 / 255, blue: 170 / 255) // Android darker_gray #AAAAAA
}
