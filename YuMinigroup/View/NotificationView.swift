//
//  NotificationView.swift
//  YuMinigroup
//
//  Android activity.NotificationActivity 대응 — 알림 목록. 누르면 읽음 처리하고 채팅방/게시글로 이동한다.
//  메인화면의 종 아이콘에서는 push되고, 푸시를 눌러 들어오면 MainView가 pushedItem을 넘겨 모달로 띄운다
//  (이때 onClose가 닫기 버튼이 되고, 화면이 뜬 직후 해당 알림을 바로 연다).
//

import SwiftUI

struct NotificationView: View {
    var pushedItem: NotificationItem?
    var onClose: (() -> Void)?

    @StateObject private var viewModel = InjectorUtils.provideNotificationViewModel()

    @State private var destinationItem: NotificationItem?
    @State private var isDestinationActive = false
    @State private var didOpenPushedItem = false

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            if !viewModel.state.items.isEmpty {
                notificationList
            } else if viewModel.state.isLoading {
                ProgressView()
            } else {
                emptyNotice
            }

            NavigationLink(isActive: $isDestinationActive) {
                destination
            } label: {
                EmptyView()
            }
            .hidden()
        }
        .navigationTitle("알림")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if let onClose = onClose {
                    Button("닫기", action: onClose)
                        .toolbarItemStyle()
                }
            }
        }
        .toast(message: $viewModel.state.message)
        .onAppear {
            // 모달이 뜨는 애니메이션이 끝난 뒤에 이동한다(GroupMainView.handleCreated와 같은 이유).
            if let pushedItem = pushedItem, !didOpenPushedItem {
                didOpenPushedItem = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    openNotification(pushedItem)
                }
            }
        }
    }

    private var notificationList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.state.items) { item in
                    Button(action: { openNotification(item) }) {
                        NotificationRow(item: item)
                    }
                    .buttonStyle(.plain)

                    Color(white: 0.96)
                        .frame(height: 1)
                }
            }
        }
    }

    private var emptyNotice: some View {
        VStack(spacing: 8) {
            Text("🔔")
                .font(.system(size: 48))
                .accessibilityHidden(true)
            Text("알림이 없어요")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color(white: 0.2))
            Text("내 게시글의 새 댓글과 새 채팅 메시지를\n여기에서 알려드릴게요")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.4))
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }

    @ViewBuilder
    private var destination: some View {
        if let item = destinationItem {
            if item.type == NotificationItem.typeChat {
                ChatView(receiver: item.targetId,
                         isGroupChat: item.groupChat,
                         chatName: item.groupChat ? item.groupName : item.fromUserName)
            } else {
                ArticleView(article: NotificationView.placeholderArticle(for: item),
                            groupId: "",
                            groupKey: item.groupKey,
                            onDeleted: { _ in },
                            onUpdated: { _ in })
            }
        }
    }

    private func openNotification(_ item: NotificationItem) {
        viewModel.markAsRead(item)
        NotificationHelper.shared.removeDeliveredNotification(key: item.key)
        guard item.type == NotificationItem.typeChat || item.type == NotificationItem.typeReply else {
            return
        }
        destinationItem = item
        isDestinationActive = true
    }

    // 게시글 내용은 ArticleViewModel이 key로 불러온다. 댓글 알림은 게시글 작성자에게만 오므로 본인 글이다.
    private static func placeholderArticle(for item: NotificationItem) -> ArticleItem {
        ArticleItem(
            id: "",
            key: item.targetId,
            uid: PreferenceManager.shared.user?.uid ?? "",
            name: "",
            title: "",
            content: "",
            images: [],
            youtubeId: nil,
            youtubePosition: nil,
            replyCount: 0,
            timestamp: nil,
            isAuth: true
        )
    }
}
