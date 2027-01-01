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

private extension Color {
    static let sendButtonActive = Color(red: 255 / 255, green: 64 / 255, blue: 129 / 255) // Android colorAccent #FF4081
    static let inputBarGray = Color(red: 170 / 255, green: 170 / 255, blue: 170 / 255) // Android darker_gray #AAAAAA
}
