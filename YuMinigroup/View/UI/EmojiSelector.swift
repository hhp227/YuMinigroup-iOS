//
//  EmojiSelector.swift
//  YuMinigroup
//
//  채팅 입력창 아래, 키보드 자리에 펼치는 이모티콘 선택 칸 (Android EmojiListAdapter 대응)
//

import SwiftUI

struct EmojiSelector: View {
    let onSelect: (String) -> Void

    private static let emojis = [
        "😀", "😁", "😂", "😃", "😄", "😅", "😆", "😉",
        "😊", "😋", "😎", "😍", "😘", "😗", "😙", "😚",
        "☺️", "🙂", "🤗", "😇", "🤓", "🤔", "😐", "😑",
        "😶", "🙄", "😏", "😣", "😥", "😮", "🤐", "😯",
        "😪", "😫", "😴", "😌", "😛", "😜", "😝", "😒",
        "😓", "😔", "😕", "🙃", "🤑", "😲", "😷", "🤒",
        "🤕", "☹️", "🙁", "😖", "😞", "😟", "😤", "😢",
        "😭", "😦", "😧", "😨", "😩", "😬", "😰", "😱",
        "😳", "😵", "😡", "😠", "😈", "👿", "👹", "👺",
        "💀", "👻", "👽", "🤖", "💩", "😺", "😸", "😹",
        "😻", "😼", "😽", "🙀", "😿", "😾", "👦", "👧",
        "👨", "👩", "👴", "👵", "👶", "👱", "👮", "👲",
        "👳", "👷", "⛑️", "👸", "💂", "🕵", "🎅", "👰",
        "👼", "💆", "💇", "🙍", "🙎", "🙅", "🙆", "💁",
        "🙋", "🙇", "🙌", "🙏", "🗣", "👤", "👥", "🚶",
        "🏃", "👯", "💃", "🕴", "👫", "👬", "👭", "💏"
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 0) {
                ForEach(EmojiSelector.emojis, id: \.self) { emoji in
                    Button(action: { onSelect(emoji) }) {
                        Text(emoji)
                            .font(.system(size: 26))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                }
            }
            .padding(4)
        }
        .background(Color(uiColor: .secondarySystemBackground).ignoresSafeArea(edges: .bottom))
    }
}
