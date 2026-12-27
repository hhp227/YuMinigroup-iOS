//
//  NotificationRow.swift
//  YuMinigroup
//
//  Android notification_item.xml 대응 — 아이콘 48 + 제목/시간 + 내용 2줄 + 안 읽음 점.
//

import SwiftUI

struct NotificationRow: View {
    let item: NotificationItem

    private var isChat: Bool {
        item.type == NotificationItem.typeChat
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(isChat ? "💬" : "📝")
                .font(.system(size: 20))
                .frame(width: 48, height: 48)
                .background((isChat ? Color.blue : Color.orange).opacity(0.1))
                .clipShape(Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(white: 0.2))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Text(DateUtil.relative(item.timestamp))
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .fixedSize()
                }

                HStack(alignment: .top, spacing: 8) {
                    Text(item.body)
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.4))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)

                    if !item.read {
                        Circle()
                            .fill(Color(red: 1, green: 0.294, blue: 0.506)) // #FF4B81
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                            .accessibilityLabel("읽지 않음")
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(item.read ? Color.white : Color(red: 1, green: 0.984, blue: 0.988)) // #FFFBFC
        .contentShape(Rectangle())
    }
}
