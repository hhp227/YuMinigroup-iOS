//
//  ChatView.swift
//  YuMinigroup
//
//  Android activity/ChatActivity(activity_chat.xml) 대응 — 채팅 화면(그룹/1:1 공용). Android는
//  RecyclerView.OnScrollListener(맨 위 도달 시 fetchPreviousPage, onLayoutChange로 "가까이 있을 때만"
//  스크롤)를 쓰지만, SwiftUI에는 그 자리에 ScrollViewReader + 행별 onAppear/onDisappear로 같은 효과를
//  낸다: 첫 행 onAppear가 "맨 위 도달"을, 마지막 행 onAppear/onDisappear가 "바닥 근처 여부"(isNearBottom,
//  KnuMiniGroup-iOS 채팅 키보드 픽스와 동일한 판정 기준)를 각각 대신한다.
//
//  separated/showsTimestamp는 인덱스 기반으로 매 렌더마다 다시 계산한다(Android MessageListAdapter가
//  bind 시점에 계산하는 것과 동일 — 별도로 캐싱하지 않아도 messages 배열이 60개 안팎인 채팅 특성상
//  비용이 크지 않다).
//
//  scrollCommand 처리: forceBottom은 첫 발생(초기 로드)에는 애니메이션 없이, 이후(전송)에는
//  withAnimation으로 부드럽게 내려간다. softBottom(실시간 수신)도 "이후" 스크롤과 같은 성격이라
//  withAnimation을 쓴다. preservePosition(이전 페이지 로드)은 Android RecyclerView처럼 보고 있던 메시지가
//  그 자리에 있게 하는 즉시 보정이라 애니메이션을 주지 않는다 — 여기 애니메이션 여부는
//  브리프가 명시한 "forceBottom 초기 1회 무-애니메이션" 규칙을 자연스럽게 확장한 판단이다.
//

import Photos
import SwiftUI

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel

    @Environment(\.presentationMode) private var presentationMode

    @State private var showsLeaveAlert = false
    @State private var isNearBottom = true
    @State private var didPerformInitialScroll = false
    @State private var visibleMessageKeys: Set<String> = []
    @State private var rowFrames = ChatRowFrames()
    @State private var viewportHeight: CGFloat = 0
    @State private var isFarFromBottom = false
    @State private var selectorHeight: CGFloat = 320    // 마지막으로 뜬 키보드 높이. 선택 칸을 같은 높이로 연다
    @State private var showsSelectionLimitAlert = false
    @State private var picture: ChatPicture?
    @State private var showsFilePicker = false
    @State private var pickedFileURL: URL?              // 파일 선택기가 다 닫힌 뒤에 확인 창을 띄우려고 잠시 둔다
    @State private var openingFile: MessageItem?

    @FocusState private var isInputFocused: Bool

    private static let scrollSpaceName = "chatScrollView"

    // 최신 메시지에서 멀어졌을 때만 버튼을 보인다 — 아래에 메시지가 5개 이상 남았거나 화면 높이보다 더 올라간 경우
    private var showsJumpToBottom: Bool {
        let messages = viewModel.state.messages

        guard let lastVisibleIndex = messages.lastIndex(where: { visibleMessageKeys.contains($0.key) }) else {
            return false
        }
        let itemsBelow = messages.count - 1 - lastVisibleIndex

        return itemsBelow > 0 && (itemsBelow > 4 || isFarFromBottom)
    }

    init(receiver: String?, isGroupChat: Bool, chatName: String) {
        _viewModel = StateObject(wrappedValue: InjectorUtils.provideChatViewModel(receiver: receiver, isGroupChat: isGroupChat, chatName: chatName))
    }

    var body: some View {
        content
            .alert("파일 첨부", isPresented: isPresented($viewModel.state.selectedFile), presenting: viewModel.state.selectedFile) { file in
                Button("취소", role: .cancel) {
                    viewModel.cancelFile(file)
                }
                Button("전송") {
                    viewModel.sendFile(file)
                }
            } message: { file in
                Text("\(file.name) (\(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)))\n이 파일을 보낼까요?")
            }
            .alert("파일 받기", isPresented: isPresented($openingFile), presenting: openingFile) { file in
                Button("취소", role: .cancel) {}
                Button("받기") {
                    openFile(file)
                }
            } message: { file in
                Text(file.fileOpenMessage)
            }
            .sheet(isPresented: $showsFilePicker, onDismiss: {
                if let url = pickedFileURL {
                    pickedFileURL = nil
                    viewModel.selectFile(url)
                }
            }) {
                DocumentPicker { url in
                    pickedFileURL = url
                    showsFilePicker = false
                }
                .ignoresSafeArea()
            }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if viewModel.isChatAvailable {
                messageList
            } else {
                unavailableNotice
            }

            InputBarDivider()

            composer

            if viewModel.state.inputSelector == .emoji {
                EmojiSelector { emoji in
                    viewModel.inputMessage += emoji
                }
                .frame(height: selectorHeight)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if viewModel.state.inputSelector == .image {
                ImageSelector(images: viewModel.state.localImages, selectedImage: viewModel.state.selectedImage, onSelect: selectImage)
                    .frame(height: selectorHeight)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.state.inputSelector)
        .navigationTitle(viewModel.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toast(message: $viewModel.state.message)
        .toolbar {
            // Android ChatActivity 옵션 메뉴 "신고하기" 대응
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("신고하기", role: .destructive) {
                        reportChat()
                    }
                    // 그룹 채팅방은 그룹을 탈퇴하면 목록에서 빠지므로 1:1 채팅방에만 둔다
                    if !viewModel.isGroupChat {
                        Button("채팅방 나가기", role: .destructive) {
                            showsLeaveAlert = true
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .toolbarItemStyle()
                }
            }
        }
        .alert("채팅방 나가기", isPresented: $showsLeaveAlert) {
            Button("취소", role: .cancel) {}
            Button("나가기", role: .destructive) {
                viewModel.deleteChatRoom()
            }
        } message: {
            Text("채팅방을 나가면 내 대화 내용이 모두 삭제되고 되돌릴 수 없습니다. 상대방의 대화 내용은 그대로 남습니다.")
        }
        .alert("안내", isPresented: $showsSelectionLimitAlert) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("1개만 선택할 수 있습니다.")
        }
        .fullScreenCover(item: $picture) { picture in
            PictureView(images: [picture.id], initialIndex: 0)
        }
        .onChange(of: isInputFocused) { isFocused in
            if isFocused {
                viewModel.hideSelector()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notification in
            updateSelectorHeight(notification)
        }
        .onChange(of: viewModel.state.isLeft) { isLeft in
            if isLeft {
                presentationMode.wrappedValue.dismiss()
            }
        }
        .onAppear {
            viewModel.onWillPrependMessages = { [rowFrames] firstKey in
                rowFrames.captureAnchor(excluding: firstKey)
            }
            viewModel.startObserving()
        }
        .onDisappear {
            viewModel.stopObserving()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            viewModel.resumeObservingIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            viewModel.leaveChatRoom()
        }
    }

    // 키보드 높이에는 아래 안전 영역이 들어 있으므로 뺀다
    private func updateSelectorHeight(_ notification: Notification) {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }

        if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
            let height = frame.height - (window?.safeAreaInsets.bottom ?? 0)

            // 외장 키보드를 쓰면 도구 막대만 떠서 높이가 아주 작다
            if height > 150 {
                selectorHeight = height
            }
        }
    }

    private func selectImage(_ image: PHAsset) {
        if let selectedImage = viewModel.state.selectedImage, selectedImage != image {
            showsSelectionLimitAlert = true
        } else {
            viewModel.toggleImage(image)
        }
    }

    // 값이 있는 동안 창을 띄우고, 창이 닫히면 값을 비운다
    private func isPresented<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { isPresented in
            if !isPresented {
                item.wrappedValue = nil
            }
        })
    }

    private func openFile(_ file: MessageItem) {
        if let url = file.downloadUrl {
            UIApplication.shared.open(url)
        } else {
            viewModel.state.message = "파일을 열 수 없습니다."
        }
    }

    private func showPicture(_ url: String) {
        picture = ChatPicture(id: url)
    }

    // Android ChatActivity "신고하기" 대응 — 채팅방 단위로 신고하고 문제 메시지는 사유에 적게 한다.
    private func reportChat() {
        let chatLabel = viewModel.isGroupChat ? "그룹 채팅방" : "1:1 채팅 상대"
        var details = "\(chatLabel): \(viewModel.chatName) (\(viewModel.receiver ?? ""))\n"

        details += "신고자: \(PreferenceManager.shared.user?.uid ?? "")\n"
        details += "문제가 된 메시지의 내용과 보낸 시각을 사유에 함께 적어 주세요.\n"
        ReportHelper.report(target: "채팅방", details: details) {
            viewModel.state.message = ReportHelper.fallbackMessage
        }
    }

    // MARK: - 채팅 불가 안내 (Firebase 미구성/로그인 사용자 없음/receiver 없음)

    private var unavailableNotice: some View {
        VStack {
            Spacer()

            Text("채팅을 사용할 수 없습니다")
                .foregroundColor(.secondary)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.957, green: 0.980, blue: 1.0))
    }

    // MARK: - 메시지 목록 (rv_message 대응)

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(viewModel.state.messages.enumerated()), id: \.element.key) { index, message in
                        VStack(spacing: 0) {
                            if showsDate(at: index) {
                                DateChip(timestamp: message.timestamp)
                                    .padding(.top, 8)
                                    .padding(.bottom, 4)
                            }

                            MessageRow(
                                item: message,
                                isMine: message.from == PreferenceManager.shared.user?.uid,
                                separated: isSeparated(at: index),
                                showsTimestamp: showsTimestamp(at: index),
                                unreadCount: viewModel.unreadCount(for: message),
                                onImageClick: showPicture,
                                onFileClick: { openingFile = $0 }
                            )
                        }
                        .background(rowFrameReader(key: message.key))
                        .id(message.key)
                        .onAppear {
                            visibleMessageKeys.insert(message.key)
                            if index == 0 {
                                viewModel.fetchPreviousPage()
                            }
                            if index == viewModel.state.messages.count - 1 {
                                isNearBottom = true
                            }
                        }
                        .onDisappear {
                            visibleMessageKeys.remove(message.key)
                            rowFrames.frames[message.key] = nil
                            if index == viewModel.state.messages.count - 1 {
                                isNearBottom = false
                            }
                        }
                    }

                    if let pending = viewModel.state.pendingMessage {
                        MessageRow(item: pending, isMine: true, separated: true, showsTimestamp: true, unreadCount: 0)
                            .id(pending.key)
                    }
                }
                .background(
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: ChatContentBottomPreferenceKey.self,
                            value: geometry.frame(in: .named(ChatView.scrollSpaceName)).maxY
                        )
                    }
                )
            }
            .coordinateSpace(name: ChatView.scrollSpaceName)
            .background(
                GeometryReader { geometry in
                    Color(red: 0.957, green: 0.980, blue: 1.0)
                        .onAppear { viewportHeight = geometry.size.height }
                        .onChange(of: geometry.size.height) { viewportHeight = $0 }
                }
            )
            .onPreferenceChange(ChatContentBottomPreferenceKey.self) { contentBottom in
                // 스크롤할 때마다 호출되므로 값이 바뀔 때만 상태를 갱신한다
                let isFar = (contentBottom ?? 0) - viewportHeight > viewportHeight

                if isFarFromBottom != isFar {
                    isFarFromBottom = isFar
                }
            }
            .overlay(alignment: .bottom) {
                ZStack {
                    if showsJumpToBottom {
                        JumpToBottomButton {
                            guard let lastKey = viewModel.state.messages.last?.key else {
                                return
                            }
                            withAnimation {
                                proxy.scrollTo(lastKey, anchor: .bottom)
                            }
                        }
                        .padding(.bottom, 16)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: showsJumpToBottom)
            }
            .onChange(of: viewModel.state.inputSelector) { inputSelector in
                // 선택 칸이 열려 목록이 줄어들면 보고 있던 마지막 메시지가 가려지지 않게 한다
                if inputSelector != .none, isNearBottom, let lastKey = viewModel.state.pendingMessage?.key ?? viewModel.state.messages.last?.key {
                    DispatchQueue.main.async {
                        withAnimation {
                            proxy.scrollTo(lastKey, anchor: .bottom)
                        }
                    }
                }
            }
            .onChange(of: viewModel.state.scrollCommand) { command in
                guard let command = command else {
                    return
                }
                switch command.kind {
                case .forceBottom:
                    if didPerformInitialScroll {
                        withAnimation {
                            proxy.scrollTo(command.key, anchor: .bottom)
                        }
                    } else {
                        proxy.scrollTo(command.key, anchor: .bottom)
                        didPerformInitialScroll = true
                    }
                case .softBottom:
                    if isNearBottom {
                        withAnimation {
                            proxy.scrollTo(command.key, anchor: .bottom)
                        }
                    }
                case .preservePosition:
                    if let anchor = rowFrames.takeAnchor(), let unitPoint = anchor.unitPoint(viewportHeight: viewportHeight) {
                        proxy.scrollTo(anchor.key, anchor: unitPoint)
                    } else {
                        proxy.scrollTo(command.key, anchor: .top)
                    }
                }
            }
        }
    }

    private func rowFrameReader(key: String) -> some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .named(ChatView.scrollSpaceName))

            Color.clear
                .onAppear { rowFrames.frames[key] = frame }
                .onChange(of: frame) { rowFrames.frames[key] = $0 }
        }
    }

    // 그날의 첫 메시지 위에만 날짜를 표시한다(첫 메시지이거나 이전 메시지와 날짜가 다를 때)
    private func showsDate(at index: Int) -> Bool {
        guard index > 0 else {
            return true
        }
        let messages = viewModel.state.messages

        return !Calendar.current.isDate(DateChip.date(messages[index - 1].timestamp), inSameDayAs: DateChip.date(messages[index].timestamp))
    }

    // Android MessageListAdapter.isSeparated(position, messageItem) 대응 — i==0이거나 이전 메시지와
    // 같은 분("a h:mm")·같은 발신자가 아니면 묶음의 첫 메시지.
    private func isSeparated(at index: Int) -> Bool {
        guard index > 0, !showsDate(at: index) else {
            return true
        }
        let messages = viewModel.state.messages
        let previous = messages[index - 1]
        let current = messages[index]

        return MessageRow.timeStamp(previous.timestamp) != MessageRow.timeStamp(current.timestamp) || previous.from != current.from
    }

    // Android MessageListAdapter.isTimestampVisible(position, messageItem) 대응 — 마지막이거나 다음
    // 메시지와 같은 분·같은 발신자가 아니면 묶음의 마지막 메시지.
    private func showsTimestamp(at index: Int) -> Bool {
        let messages = viewModel.state.messages

        guard index + 1 < messages.count, !showsDate(at: index + 1) else {
            return true
        }
        let current = messages[index]
        let next = messages[index + 1]

        return MessageRow.timeStamp(current.timestamp) != MessageRow.timeStamp(next.timestamp) || current.from != next.from
    }

    // MARK: - 입력 바 (et_input_msg/cv_btn_send 대응)

    private var composer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                actionButton("face.smiling", label: "이모티콘") {
                    viewModel.showEmojiSelector()
                }

                actionButton("paperclip", label: "파일 첨부") {
                    viewModel.hideSelector()
                    showsFilePicker = true
                }

                actionButton("photo", label: "사진 선택", isSelected: viewModel.state.selectedImage != nil) {
                    viewModel.showImageSelector()
                }

                Spacer()
            }
            .padding(.horizontal, 4)

            Divider()

            HStack(spacing: 5) {
                TextField("메시지를 입력하세요.", text: $viewModel.inputMessage)
                    .textFieldStyle(.plain)
                    .focused($isInputFocused)
                    .padding(.leading, 5)

                SendButton(isActive: canSend) {
                    viewModel.actionSend()
                }
                .disabled(viewModel.state.isSending)
            }
            .padding(5)
        }
        .background(Color(uiColor: .systemBackground))
        .disabled(!viewModel.isChatAvailable)
    }

    private func actionButton(_ systemName: String, label: String, isSelected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: {
            isInputFocused = false
            action()
        }) {
            Image(systemName: systemName)
                .font(.system(size: 20))
                .foregroundColor(isSelected ? .accentColor : .gray)
                .frame(width: 44, height: 40)
        }
        .accessibilityLabel(label)
    }

    private var canSend: Bool {
        !viewModel.state.isSending && (!isInputEmpty || viewModel.state.selectedImage != nil)
    }

    private var isInputEmpty: Bool {
        viewModel.inputMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// 메시지 목록의 아래쪽 끝이 스크롤 영역에서 얼마나 아래에 있는지 전달한다
private struct ChatContentBottomPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat?

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

// 화면에 있는 메시지의 위치를 기억한다. 스크롤할 때마다 바뀌므로 화면을 다시 그리지 않도록 참조 타입으로 둔다
private final class ChatRowFrames {
    struct Anchor {
        let key: String
        let frame: CGRect

        // scrollTo는 행과 스크롤 영역에서 같은 비율의 지점을 맞추므로, 행이 원래 위치에 오는 비율을 구한다
        func unitPoint(viewportHeight: CGFloat) -> UnitPoint? {
            let space = viewportHeight - frame.height

            return space > 0 && frame.minY <= space ? UnitPoint(x: 0.5, y: frame.minY / space) : nil
        }
    }

    var frames: [String: CGRect] = [:]

    private var anchor: Anchor?

    // 맨 위에 있던 메시지는 날짜와 이름이 사라져 높이가 바뀔 수 있으므로 기준에서 뺀다
    func captureAnchor(excluding firstKey: String?) {
        anchor = frames
            .filter { $0.key != firstKey && $0.value.minY >= 0 }
            .min { $0.value.minY < $1.value.minY }
            .map { Anchor(key: $0.key, frame: $0.value) }
    }

    func takeAnchor() -> Anchor? {
        defer { anchor = nil }
        return anchor
    }
}

// 크게 볼 이미지의 URL
private struct ChatPicture: Identifiable {
    let id: String
}

private struct DateChip: View {
    let timestamp: Int64

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter
    }()

    static func date(_ millis: Int64) -> Date {
        Date(timeIntervalSince1970: TimeInterval(millis) / 1000)
    }

    var body: some View {
        Text(DateChip.formatter.string(from: DateChip.date(timestamp)))
            .font(.system(size: 12))
            .foregroundColor(.black.opacity(0.6))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.08)))
            .frame(maxWidth: .infinity)
    }
}

private struct JumpToBottomButton: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down")
                Text("아래로 이동")
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.accentColor)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(Capsule().fill(Color.white))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        }
    }
}
