//
//  ChatViewModel.swift
//  YuMinigroup
//
//  Android viewmodel/ChatViewModel.java 대응 — 채팅 화면(그룹/1:1 공용)의 상태. Android는
//  RecyclerView.OnScrollListener + LinearLayoutManager.scrollToPositionWithOffset으로 스크롤을
//  명령했지만, SwiftUI에는 그 자리에 ScrollCommand(Equatable, UUID token 포함)를 흘려보내
//  ChatView가 .onChange(of:)로 받아 ScrollViewReader.scrollTo를 호출하게 한다(같은 key로 다시
//  스크롤해야 하는 경우에도 onChange가 재발화하도록 token을 매번 새로 발급한다).
//
//  fetchMessages(previousCount:previousCursor:)의 성공 처리(onFetchSuccess)는 Android
//  fetchMessageList의 onSuccess 로직(insertPosition/firstMessageKey/addedCount)을 그대로 옮기되,
//  knownKeys(Set<String>)로 낙관적 전송분/childAdded 재생분과의 key 중복을 추가로 걸러낸다(스펙 §3.5
//  개선 2 — Android는 이 중복 제거가 없다).
//
//  isChatAvailable은 Android의 "mReceiver != null"보다 엄격하다 — Firebase 미구성(repository.isAvailable
//  false)이거나 로그인 사용자의 uid가 없으면 애초에 화면을 못 쓰게 막는다(스펙 §4.4 "Firebase
//  미구성이면... 채팅을 사용할 수 없습니다").
//
//  startObserving()은 초기 로드(fetchMessages(previousCount: 0, ...))가 끝나기 전에 호출될 수 있다
//  (ChatView.onAppear는 SwiftUI 뷰 마운트와 거의 동시에 발화하는 반면, Firebase 콜백은 네트워크/캐시
//  라운드트립 뒤라 보통 더 늦다). 이때 곧바로 observeNewMessages(afterKey: state.messages.last?.key)를
//  부르면 messages가 아직 비어 있어 afterKey가 nil이 되고, ChatRemoteDataSource가 필터 없는 bare
//  reference로 childAdded를 붙이게 된다 — Firebase의 childAdded는 리스너 부착 시 기존 자식 전체를
//  즉시 재생하므로, 대화방 전체 이력이 한 번에 밀려들어와 LIMIT=15 페이징이 사실상 무력화된다(스펙
//  §3.5 "초기 로드 후" 전제 위반). 그래서 isInitialLoadComplete/isObservingRequested 두 플래그로 실제
//  observeNewMessages 호출을 초기 로드 완료 시점까지 미룬다 — startObserving/stopObserving의 시그니처와
//  ChatView 호출부(onAppear/onDisappear)는 브리프 그대로다.
//
//  Task 12(3차): isInitialLoadComplete는 초기 로드가 "성공"했을 때만 true가 된다(fetchMessages의
//  .success 분기). 실패 시에도 무조건 완료 처리하면 messages가 여전히 비어 있는 채로 afterKey가
//  nil이 되어 위와 같은 전체 재생 문제가 실패 케이스에서도 그대로 발생하므로, 실패 시에는 관찰을
//  보류하고 재진입(화면 재생성)으로 초기 로드가 다시 성공할 때까지 기다린다. 실패 토스트는 기존대로
//  노출한다.
//

import Photos
import UIKit

// 키보드 자리에 펼치는 선택 칸
enum InputSelector {
    case none

    case emoji

    case image
}

final class ChatViewModel: ObservableObject {
    struct ScrollCommand: Equatable {
        enum Kind: Equatable {
            case forceBottom    // 초기 로드 완료 / 내가 보낸 메시지
            case softBottom     // 실시간 수신 — 바닥 근처일 때만 스크롤
            case preservePosition    // 이전 페이지 로드 — 보고 있던 메시지의 위치를 유지
        }

        let kind: Kind
        let key: String    // 스크롤 기준 메시지 key
        let token: UUID     // 값이 같아도 onChange가 재발화하도록 매번 새로 발급
    }

    struct State {
        var messages: [MessageItem] = []
        var message: String?             // 토스트
        var scrollCommand: ScrollCommand?
        var isLeft = false               // 채팅방 나가기 완료 — 화면을 닫는다
        var pendingMessage: MessageItem? // 업로드 중이거나 실패한 이미지, 파일 메시지 — 목록 맨 아래에 보여준다
        var localImages: PHFetchResult<PHAsset>?
        var selectedImage: PHAsset?      // 한 번에 한 장만 보낼 수 있다
        var selectedFile: LocalFile?     // 골랐지만 아직 보낼지 확인하지 않은 파일
        var inputSelector = InputSelector.none
        var isSending = false
    }

    @Published var state = State()
    @Published var inputMessage = ""
    @Published private var readStatus: ReadStatus?

    let receiver: String?
    let isGroupChat: Bool
    let chatName: String

    private static let limit = 15
    private static let imageFailureMessage = "이미지를 보내지 못했습니다."
    private static let fileFailureMessage = "파일을 보내지 못했습니다."

    // 이전 페이지를 목록에 넣기 직전에 부른다. 인자는 지금까지 맨 위에 있던 메시지의 key
    var onWillPrependMessages: ((String?) -> Void)?

    private var cursor: String?
    private var firstMessageKey: String?
    private var hasRequestedMore = false
    private var knownKeys = Set<String>()      // 낙관적 전송/childAdded 재생분 중복 제거(개선 2)
    private var observerHandle: UInt?
    private var isInitialLoadComplete = false  // 초기 로드 완료 전 observeNewMessages 지연(위 헤더 코멘트)
    private var isInitialLoading = false
    private var isObservingRequested = false
    private var isReading = false              // 채팅방이 화면에 보이는 동안에만 읽은 것으로 처리한다
    private var lastReadKey: String?

    private let repository: ChatRepository
    private let imageRepository: ImageRepository
    private let fileRepository: FileRepository
    private let notificationRepository: NotificationRepository

    init(receiver: String?,
         isGroupChat: Bool,
         chatName: String,
         repository: ChatRepository,
         imageRepository: ImageRepository,
         fileRepository: FileRepository,
         notificationRepository: NotificationRepository) {
        self.receiver = receiver
        self.isGroupChat = isGroupChat
        self.chatName = chatName
        self.repository = repository
        self.imageRepository = imageRepository
        self.fileRepository = fileRepository
        self.notificationRepository = notificationRepository
        if isChatAvailable {
            repository.observeReadStatus(currentUid: PreferenceManager.shared.user?.uid ?? "", receiver: receiver ?? "", isGroupChat: isGroupChat) { [weak self] readStatus in
                self?.readStatus = readStatus
            }
            fetchMessages(previousCount: 0, previousCursor: nil)
        } else {
            isInitialLoadComplete = true   // 애초에 로드할 게 없으니 지연 없이 바로 완료 처리
        }
    }

    deinit {
        repository.removeReadStatusObserver()
    }

    // Android "mReceiver != null" 대응 확장 — Firebase 미구성/로그인 사용자 없음도 함께 막는다.
    var isChatAvailable: Bool {
        receiver != nil && repository.isAvailable && PreferenceManager.shared.user?.uid != nil
    }

    // Android ChatActivity.onCreate의 액션바 타이틀 조립 대응.
    var navigationTitle: String {
        chatName + (isGroupChat ? " 그룹채팅방" : "")
    }

    // Android ChatViewModel.fetchPreviousPage() 대응 — 커서 없거나 이미 요청 중이면 무시.
    func fetchPreviousPage() {
        guard !hasRequestedMore, cursor != nil else {
            return
        }
        let previousCursor = cursor

        hasRequestedMore = true
        fetchMessages(previousCount: state.messages.count, previousCursor: previousCursor)
        cursor = nil
    }

    func showEmojiSelector() {
        state.inputSelector = .emoji
    }

    // 열 때마다 새로 읽어 방금 찍은 사진도 보이게 한다.
    func showImageSelector() {
        imageRepository.requestAuthorization { [weak self] isGranted in
            if isGranted {
                self?.state.inputSelector = .image
                self?.imageRepository.fetchImages { [weak self] images in
                    self?.state.localImages = images
                }
            } else {
                self?.state.message = "사진을 보내려면 설정에서 사진 접근을 허용해 주세요."
            }
        }
    }

    func hideSelector() {
        if state.inputSelector != .none {
            state.inputSelector = .none
        }
    }

    // 이미 선택한 사진이면 선택을 푼다.
    func toggleImage(_ image: PHAsset) {
        state.selectedImage = image == state.selectedImage ? nil : image
    }

    // Android ChatViewModel.actionSend() 대응 — 검증 순서(빈 입력 → 대상 없음 → 전송 불가)까지 동일.
    func actionSend() {
        let trimmed = inputMessage.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !state.isSending else {
            return
        }
        hideSelector()
        guard !trimmed.isEmpty || state.selectedImage != nil else {
            state.message = "메시지를 입력하세요."
            return
        }
        guard let receiver = receiver else {
            state.message = "채팅 대상 정보가 없습니다."
            return
        }
        guard let user = PreferenceManager.shared.user, let uid = user.uid else {
            state.message = "채팅을 사용할 수 없습니다."
            return
        }
        if let image = state.selectedImage {
            state.selectedImage = nil
            inputMessage = ""
            sendImage(image, text: trimmed, user: user, uid: uid, receiver: receiver)
        } else if let sent = repository.sendMessage(user: user, receiver: receiver, isGroupChat: isGroupChat, text: trimmed) {
            // 전송에 실패해 남겨 둔 메시지는 다음 메시지를 보낼 때 치운다
            state.pendingMessage = nil
            inputMessage = ""
            addSentMessage(sent)
        } else {
            state.message = "채팅을 사용할 수 없습니다."
        }
    }

    func selectFile(_ url: URL) {
        do {
            state.selectedFile = try fileRepository.getFile(url)
        } catch {
            state.message = error.localizedDescription
        }
    }

    func cancelFile(_ file: LocalFile) {
        state.selectedFile = nil
        fileRepository.removeFile(file)
    }

    // 전송 도중 화면을 나가도 끝까지 보내도록 콜백에서 self를 붙잡아 둔다.
    func sendFile(_ file: LocalFile) {
        guard !state.isSending else {
            state.message = "전송 중입니다. 잠시 후 다시 시도해 주세요."
            cancelFile(file)
            return
        }
        guard let receiver = receiver, let user = PreferenceManager.shared.user, let uid = user.uid else {
            state.message = "채팅을 사용할 수 없습니다."
            cancelFile(file)
            return
        }
        let key = UUID().uuidString

        state.selectedFile = nil
        state.isSending = true
        state.pendingMessage = MessageItem(key: key, from: uid, name: user.name ?? "", message: MessageItem.fileMessage(fileName: file.name),
                                           type: "file", seen: false, timestamp: Int64(Date().timeIntervalSince1970 * 1000),
                                           fileName: file.name, fileSize: file.size, isSending: true)
        state.scrollCommand = ScrollCommand(kind: .forceBottom, key: key, token: UUID())
        repository.addChatFile(uid: uid, file: file) { result in
            self.fileRepository.removeFile(file)
            switch result {
            case .success(let url):
                self.sendFileMessage(file: file, url: url, user: user, receiver: receiver)
            case .failure:
                self.onUploadFailure(text: "", message: ChatViewModel.fileFailureMessage)
            }
        }
    }

    private func addSentMessage(_ sent: MessageItem) {
        knownKeys.insert(sent.key)
        state.messages.append(sent)
        markAsRead()
        state.scrollCommand = ScrollCommand(kind: .forceBottom, key: sent.key, token: UUID())
    }

    // 전송 도중 화면을 나가도 끝까지 보내도록 여기서부터는 self를 붙잡아 둔다.
    private func sendImage(_ image: PHAsset, text: String, user: User, uid: String, receiver: String) {
        let key = UUID().uuidString

        state.isSending = true
        state.pendingMessage = MessageItem(key: key, from: uid, name: user.name ?? "", message: MessageItem.imageMessage(text: text),
                                           type: "image", seen: false, timestamp: Int64(Date().timeIntervalSince1970 * 1000), isSending: true)
        state.scrollCommand = ScrollCommand(kind: .forceBottom, key: key, token: UUID())
        imageRepository.requestThumbnail(image) { [weak self] thumbnail in
            if self?.state.pendingMessage?.key == key {
                self?.state.pendingMessage?.localImage = thumbnail
            }
        }
        imageRepository.compressImage(image) { result in
            switch result {
            case .success(let imageData):
                self.uploadImage(imageData, text: text, user: user, uid: uid, receiver: receiver)
            case .failure:
                self.onUploadFailure(text: text, message: ChatViewModel.imageFailureMessage)
            }
        }
    }

    private func uploadImage(_ imageData: Data, text: String, user: User, uid: String, receiver: String) {
        repository.addChatImage(uid: uid, imageData: imageData) { result in
            switch result {
            case .success(let url):
                if let image = UIImage(data: imageData) {
                    // 방금 올린 이미지를 다시 내려받지 않게 한다
                    RemoteImage.replace(image, for: url)
                }
                self.sendImageMessage(url: url, text: text, user: user, receiver: receiver)
            case .failure:
                self.onUploadFailure(text: text, message: ChatViewModel.imageFailureMessage)
            }
        }
    }

    private func sendImageMessage(url: String, text: String, user: User, receiver: String) {
        var sentKey: String?
        let sent = repository.sendImageMessage(user: user, receiver: receiver, isGroupChat: isGroupChat,
                                               text: MessageItem.imageMessage(text: text), image: url) { [weak self] _ in
            StorageCleaner.delete(url)
            self?.onMessageRejected(key: sentKey, text: text, message: ChatViewModel.imageFailureMessage)
        }

        sentKey = sent?.key
        onSendRequested(sent, url: url, text: text, failureMessage: ChatViewModel.imageFailureMessage)
    }

    private func sendFileMessage(file: LocalFile, url: String, user: User, receiver: String) {
        var sentKey: String?
        let sent = repository.sendFileMessage(user: user, receiver: receiver, isGroupChat: isGroupChat,
                                              text: MessageItem.fileMessage(fileName: file.name), file: file, fileUrl: url) { [weak self] _ in
            StorageCleaner.delete(url)
            self?.onMessageRejected(key: sentKey, text: "", message: ChatViewModel.fileFailureMessage)
        }

        sentKey = sent?.key
        onSendRequested(sent, url: url, text: "", failureMessage: ChatViewModel.fileFailureMessage)
    }

    // 업로드가 끝나 메시지를 보냈으면 전송 중이던 항목을 보낸 메시지로 바꾼다.
    private func onSendRequested(_ sent: MessageItem?, url: String, text: String, failureMessage: String) {
        if let sent = sent {
            state.isSending = false
            state.pendingMessage = nil
            addSentMessage(sent)
        } else {
            StorageCleaner.delete(url)
            onUploadFailure(text: text, message: failureMessage)
        }
    }

    private func onMessageRejected(key: String?, text: String, message: String) {
        if let index = state.messages.lastIndex(where: { $0.key == key }) {
            state.messages[index].isFailed = true
        }
        notifySendFailure(text: text, message: message)
    }

    private func onUploadFailure(text: String, message: String) {
        state.isSending = false
        state.pendingMessage?.isSending = false
        state.pendingMessage?.isFailed = true
        notifySendFailure(text: text, message: message)
    }

    // 그사이 새로 쓴 글이 없으면 입력했던 글을 되돌린다.
    private func notifySendFailure(text: String, message: String) {
        if inputMessage.isEmpty {
            inputMessage = text
        }
        state.message = message
    }

    // ChatView.onAppear 대응 — 초기 로드 이후 마지막 key 다음부터 실시간 수신(스펙 §3.5 개선 2).
    // 실제 부착은 초기 로드가 끝난 뒤로 미룬다(위 헤더 코멘트 — afterKey nil 전체 재생 방지).
    func startObserving() {
        isObservingRequested = true
        enterChatRoom()
        // 초기 로드에 실패했다면 화면에 돌아올 때 다시 시도한다(성공하면 그때 관찰을 시작)
        if !isInitialLoadComplete && !isInitialLoading {
            fetchMessages(previousCount: 0, previousCursor: nil)
        }
        attachObserverIfNeeded()
    }

    // 앱이 포그라운드로 돌아올 때 — 이 화면이 보이는 상태였을 때만 다시 시작한다
    func resumeObservingIfNeeded() {
        if isObservingRequested {
            startObserving()
        }
    }

    // ChatView.onDisappear 대응 — 화면 이탈 시 옵저버 해제(재진입 시 startObserving이 다시 등록).
    func stopObserving() {
        isObservingRequested = false
        leaveChatRoom()
        guard let handle = observerHandle,
              let receiver = receiver,
              let uid = PreferenceManager.shared.user?.uid else {
            return
        }
        repository.removeObserver(currentUid: uid, receiver: receiver, isGroupChat: isGroupChat, handle: handle)
        observerHandle = nil
    }

    // 채팅방이 보이는 동안 이 방의 알림을 읽음으로 유지하고 푸시를 표시하지 않는다.
    private func enterChatRoom() {
        isReading = true
        markAsRead()
        if let receiver = receiver, let uid = PreferenceManager.shared.user?.uid {
            NotificationHelper.shared.enterChatRoom(receiver)
            notificationRepository.keepAsRead(uid: uid, key: NotificationHelper.chatKey(receiver: receiver))
        }
    }

    // 화면을 벗어나거나 앱이 백그라운드로 갈 때 — 다시 보이면 startObserving이 enterChatRoom을 부른다.
    func leaveChatRoom() {
        isReading = false
        if let receiver = receiver {
            NotificationHelper.shared.leaveChatRoom(receiver)
        }
        notificationRepository.removeObserver()
    }

    // 1:1 채팅방 나가기 — 화면을 벗어날 때 부르는 leaveChatRoom()과 달리 내 대화 내용을 지운다.
    func deleteChatRoom() {
        repository.leaveChatRoom(currentUid: PreferenceManager.shared.user?.uid ?? "", receiver: receiver ?? "") { [weak self] result in
            switch result {
            case .success:
                self?.state.isLeft = true
            case .failure:
                self?.state.message = "채팅방을 나가지 못했습니다."
            }
        }
    }

    // 안 읽은 사람 수. 읽음 기록을 받지 못했으면 0
    func unreadCount(for item: MessageItem) -> Int {
        return item.isFailed ? 0 : readStatus?.unreadCount(key: item.key, from: item.from, timestamp: item.timestamp, currentUserUid: PreferenceManager.shared.user?.uid) ?? 0
    }

    // 마지막 메시지까지 읽었다고 기록한다. 이미 기록한 위치보다 뒤로 돌아가지 않는다
    private func markAsRead() {
        if isReading, let uid = PreferenceManager.shared.user?.uid, let receiver = receiver, let key = state.messages.last?.key, key > (lastReadKey ?? "") {
            lastReadKey = key
            repository.markAsRead(currentUid: uid, receiver: receiver, isGroupChat: isGroupChat, messageKey: key)
        }
    }

    private func attachObserverIfNeeded() {
        guard isObservingRequested, isInitialLoadComplete, observerHandle == nil,
              let receiver = receiver,
              let uid = PreferenceManager.shared.user?.uid else {
            return
        }
        observerHandle = repository.observeNewMessages(currentUid: uid, receiver: receiver, isGroupChat: isGroupChat, afterKey: state.messages.last?.key) { [weak self] item in
            guard let self = self, !self.knownKeys.contains(item.key) else {
                return
            }
            self.knownKeys.insert(item.key)
            self.state.messages.append(item)
            self.markAsRead()
            self.state.scrollCommand = ScrollCommand(kind: .softBottom, key: item.key, token: UUID())
        }
    }

    private func fetchMessages(previousCount: Int, previousCursor: String?) {
        guard let receiver = receiver, let uid = PreferenceManager.shared.user?.uid else {
            return
        }
        let isInitialLoad = previousCursor == nil

        if isInitialLoad {
            isInitialLoading = true
        }

        repository.fetchMessages(currentUid: uid, receiver: receiver, isGroupChat: isGroupChat, cursor: previousCursor, limit: ChatViewModel.limit) { [weak self] result in
            guard let self = self else {
                return
            }
            if isInitialLoad {
                self.isInitialLoading = false
            }
            switch result {
            case .success(let fetched):
                self.onFetchSuccess(fetched, previousCount: previousCount, previousCursor: previousCursor)
                self.markAsRead()
                // Task 12(3차) — 초기 로드 성공 시에만 관찰을 시작한다. 실패 시에도 무조건 완료
                // 처리하면 messages가 비어 있어(fetch 실패로 아무것도 안 들어옴) afterKey가 nil이
                // 되고, ChatRemoteDataSource가 필터 없는 bare reference로 childAdded를 붙여 대화방
                // 전체 이력이 한 번에 재생되는 문제(위 헤더 코멘트 §3.5)가 실패 케이스에서도 그대로
                // 발생한다. 실패하면 startObserving()이 다시 불릴 때(화면 복귀) 재시도하고, 성공할 때까지
                // 관찰은 보류한다. 실패 토스트(아래 .failure 분기)는 그대로 유지.
                if isInitialLoad {
                    self.isInitialLoadComplete = true
                    self.attachObserverIfNeeded()
                }
            case .failure(let error):
                self.hasRequestedMore = false
                self.cursor = previousCursor   // 요청 전에 비운 커서를 되돌려 다시 시도할 수 있게 한다
                self.state.message = error.localizedDescription
            }
        }
    }

    // Android ChatViewModel.fetchMessageList(...).onSuccess 이식 — 순서·조건 임의 변경 금지(브리프 원문).
    private func onFetchSuccess(_ fetched: [MessageItem], previousCount: Int, previousCursor: String?) {
        var addedCount = 0
        var newCursor: String?

        if previousCursor != nil {
            onWillPrependMessages?(state.messages.first?.key)
        }
        for item in fetched {                                   // key 오름차순
            if newCursor == nil { newCursor = item.key }        // 배치의 최고(最古) key
            if let first = firstMessageKey, first == item.key { continue }
            if firstMessageKey == nil { firstMessageKey = item.key }
            if item.key == previousCursor { continue }          // endAt inclusive 중복 제거
            if knownKeys.contains(item.key) { continue }        // 낙관적/childAdded 중복 제거(개선 2)
            knownKeys.insert(item.key)
            state.messages.insert(item, at: addedCount)     // 조회 중 새 메시지가 뒤에 붙을 수 있어 항상 맨 앞부터 채운다
            addedCount += 1
        }
        hasRequestedMore = false
        // 이전 메시지가 더 없으면 커서를 비워 두어 맨 위에 닿을 때마다 다시 조회하지 않게 한다
        if let newCursor = newCursor, previousCursor == nil || addedCount > 0 { cursor = newCursor }
        guard addedCount > 0 else { return }
        if previousCount == 0, let last = state.messages.last {
            state.scrollCommand = ScrollCommand(kind: .forceBottom, key: last.key, token: UUID())
        } else if state.messages.indices.contains(addedCount) {
            // key는 화면이 기억해 둔 위치가 없을 때만 쓰는, 이전에 맨 위였던 메시지
            state.scrollCommand = ScrollCommand(kind: .preservePosition, key: state.messages[addedCount].key, token: UUID())
        }
    }
}
