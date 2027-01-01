//
//  Tab1ViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.Tab1ViewModel 대응 — 소식 탭(게시글 목록)의 상태+페이지네이션. GroupView가
//  자신의 StateObject로 이 VM을 소유하고 Tab1View에 주입한다(GroupViewModel은 브리프 지시대로
//  건드리지 않는다 — 탭 전환/collapse 같은 범용 UI 상태만 계속 GroupViewModel 몫이다).
//
//  페이지 위치(마지막으로 읽은 글의 key)와 끝 도달 여부(stopRequestMore)는 ArticleRemoteDataSource가
//  관리하고, 이 VM은 refresh()에서 resetPaging()으로 처음부터 다시 읽게만 한다.
//

import Foundation

final class Tab1ViewModel: ObservableObject {
    struct State {
        var articles: [ArticleItem] = []
        var isLoading = false
        var isRefreshing = false
        var endReached = false
        var message: String?
    }

    @Published var state = State()

    // Task 16 추가 — Tab1View가 셀 탭에서 ArticleView(article:groupId:groupKey:...)를 만들 때 필요하다.
    // GroupView.swift(브리프 "do NOT modify" 대상)는 그대로 두고 이미 전달받은 값을 읽기 전용으로만
    // 노출한다(Tab1View의 init 시그니처 자체는 바뀌지 않으므로 GroupView의 호출부도 안 바뀐다).
    let groupId: String
    let groupKey: String?

    private static let pageSize = 10

    private static let maxShareContentLength = 100

    // 승인 없이 가입하는 소모임인지. 확인되기 전에는 게시글 본문이 공유되지 않게 false로 둔다
    private var isOpenGroup = false

    private let articleRepository: ArticleRepository

    private let groupRepository: GroupRepository

    init(groupId: String,
         groupKey: String?,
         articleRepository: ArticleRepository,
         groupRepository: GroupRepository) {
        self.groupId = groupId
        self.groupKey = groupKey
        self.articleRepository = articleRepository
        self.groupRepository = groupRepository
        fetchNextPage()
        fetchJoinType()
    }

    // 게시글 공유 문구 (Android ShareHelper 대응). 소모임 안에서 쓴 글이 밖으로 나가므로 작성자와 이미지는 넣지 않고,
    // 승인이 필요한 소모임은 본문과 유튜브 링크도 뺀다
    func shareText(for article: ArticleItem) -> String {
        let title = article.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var paragraphs = [title.isEmpty ? "[영남대 소모임]" : "[영남대 소모임] \(title)"]

        if isOpenGroup {
            let content = article.content.trimmingCharacters(in: .whitespacesAndNewlines)

            if !content.isEmpty {
                paragraphs.append(content.count > Self.maxShareContentLength ? String(content.prefix(Self.maxShareContentLength)) + "…" : content)
            }
            if let videoId = article.youtubeId, !videoId.isEmpty {
                paragraphs.append("https://youtu.be/\(videoId)")
            }
        }
        return paragraphs.joined(separator: "\n\n")
    }

    private func fetchJoinType() {
        groupRepository.fetchGroupSetting(key: groupKey) { [weak self] resource in
            switch resource {
            case .loading:
                break
            case .success(let setting):
                self?.isOpenGroup = setting.joinType == "0"
            case .error:
                self?.isOpenGroup = false
            }
        }
    }

    // Android Tab1Fragment의 RecyclerView 스크롤 리스너(마지막 아이템 노출 시 fetchNextPage) 대응.
    // 이미 로딩 중이거나 더 가져올 페이지가 없으면 무시한다.
    func loadMore() {
        guard !state.isLoading, !state.endReached else {
            return
        }
        fetchNextPage()
    }

    // Android Tab1ViewModel.refresh() 대응 — 첫 페이지부터 다시 읽고, 끝날 때까지 기다려 새로고침 표시를 유지한다.
    // 화면이 비었다가 다시 차지 않도록 기존 목록은 새 목록이 도착할 때 한 번에 바꾼다.
    @MainActor
    func refresh() async {
        // 읽는 중인 페이지가 있으면 그 응답이 페이지 위치를 되돌려 놓으므로 새로 시작하지 않고 끝나기만 기다린다.
        if !state.isLoading {
            state.isRefreshing = true
            state.endReached = false
            articleRepository.resetPaging()
            fetchNextPage()
            fetchJoinType()
        }
        // 인터넷이 끊겨 있으면 응답이 오지 않으므로 최대 10초까지만 기다린다.
        let deadline = Date().addingTimeInterval(10)

        while state.isLoading && Date() < deadline && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    // Android Tab1Fragment.mArticleActivityResultLauncher의 removeArticle 결과 반영 대응 — 이름 그대로
    // "결과 반영"만 한다. Task 16 전까지는 아무도 호출하지 않았는데(Tab1View가 PlaceholderView만 push),
    // Task 16의 ArticleView가 이 메소드의 첫 실제 호출부가 되면서 예전 구현(articleRepository.
    // deleteArticle을 여기서 다시 호출)의 문제가 드러났다: ArticleViewModel.deleteArticle()이 자신의
    // ArticleRepository로 이미 삭제 네트워크 호출을 완료한 뒤 onDeleted(article) → 이 메소드를 부르므로,
    // 예전처럼 여기서 다시 deleteArticle을 호출하면 이미 지워진 글을 또 지우려는 중복 호출이 된다.
    // 그래서 순수 로컬 상태 반영(articles 배열에서 제거)만 하도록 고쳤다 — Android
    // ActivityResultLauncher 콜백도 어댑터에서 로컬로만 제거하고 다시 삭제 API를 부르지 않는다.
    func remove(article: ArticleItem) {
        state.articles.removeAll { $0.id == article.id }
    }

    // 게시글 작성/수정 결과 반영용. Android는 수정은 updateArticleItem(position:)으로 제자리 교체하고
    // 새 글 작성은 refresh()를 다시 호출하는 두 갈래인데, 여기서는 position 대신 id로 매칭해 있으면
    // 교체·없으면 맨 앞에 삽입하는 단일 메소드로 합쳤다(Task 16/17이 작성/수정 어느 결과든 이 하나로
    // 반영할 수 있도록 하기 위함 — 물론 Task 17이 Android처럼 refresh()를 대신 호출해도 무방하다).
    func upsert(_ article: ArticleItem) {
        if let index = state.articles.firstIndex(where: { $0.id == article.id }) {
            state.articles[index] = article
        } else {
            state.articles.insert(article, at: 0)
        }
    }

    private func fetchNextPage() {
        state.isLoading = true
        articleRepository.fetchArticles(limit: Tab1ViewModel.pageSize) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                break
            case .success(let articles):
                if self.state.isRefreshing {
                    self.state.articles = []
                }
                self.state.isLoading = false
                self.state.isRefreshing = false
                // 첫 페이지를 읽는 사이 방금 쓴 글이 upsert로 먼저 들어왔을 수 있으므로 겹치는 글은 뺀다.
                let loadedIds = Set(self.state.articles.map { $0.id })

                self.state.articles.append(contentsOf: articles.filter { !loadedIds.contains($0.id) })
                self.state.endReached = articles.isEmpty || self.articleRepository.stopRequestMore
            case .error(let message, let articles):
                self.state.isLoading = false
                self.state.isRefreshing = false
                self.state.message = message
                if let articles = articles {
                    self.state.articles.append(contentsOf: articles)
                }
            }
        }
    }
}
