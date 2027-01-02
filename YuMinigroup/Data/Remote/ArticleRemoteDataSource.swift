//
//  ArticleRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.ArticleRemoteDataSource 대응 — 게시글 CRUD(Firebase Articles/{groupKey}/{articleKey})와
//  이미지 업로드(Firebase Storage article_images/{uid}). LMS가 폐쇄되어 HTML 파싱 구현을 Android와 같은
//  Firebase 구현으로 바꿨다. LMS 글 번호가 없으므로 ArticleItem.id는 Firebase key와 같다.
//
//  댓글 수는 Articles에 저장되지 않으므로 Replys/{articleKey}의 자식 수로 센다.
//

import UIKit
import FirebaseAuth
import FirebaseDatabase
import FirebaseStorage

final class ArticleRemoteDataSource {
    private let groupKey: String?

    // 마지막으로 읽은 페이지에서 가장 오래된 글의 key — 다음 페이지는 이 key보다 앞선 글이다.
    private var lastKey: String?

    private(set) var stopRequestMore = false

    private var pollReference: DatabaseReference?
    private var pollHandle: DatabaseHandle?

    init(groupKey: String?) {
        self.groupKey = groupKey
    }

    private var articlesRef: DatabaseReference? {
        guard let groupKey = groupKey, !groupKey.isEmpty else {
            return nil
        }
        return FirebaseRef.database()?.child("Articles").child(groupKey)
    }

    // MARK: - 목록 조회

    // 다음 요청이 첫 페이지부터 읽게 한다(Android setLastKey(null) 대응).
    func resetPaging() {
        lastKey = nil
        stopRequestMore = false
    }

    // 최신 글부터 limit개씩 읽는다. key는 작성 순서대로 커지므로 뒤에서부터 읽고 뒤집는다.
    func fetchArticles(limit: Int, completion: @escaping (Resource<[ArticleItem]>) -> Void) {
        completion(.loading)
        guard let articlesRef = articlesRef, let root = FirebaseRef.database() else {
            completion(.error("게시글을 불러오지 못했습니다."))
            return
        }
        var query = articlesRef.queryOrderedByKey()

        if let lastKey = lastKey {
            query = query.queryEnding(beforeValue: lastKey)
        }
        query.queryLimited(toLast: UInt(limit)).observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self = self else {
                return
            }
            let children = snapshot.children.compactMap { $0 as? DataSnapshot }
            let articles = children.compactMap { ArticleRemoteDataSource.articleItem(from: $0) }

            if let first = children.first {
                self.lastKey = first.key
            }
            self.stopRequestMore = children.count < limit
            ArticleRemoteDataSource.fetchReplyCounts(Array(articles.reversed()), root: root) { articles in
                completion(.success(articles))
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // 가입한 그룹들의 최근 글을 모아 최신순으로 limit개만 돌려준다. 최신 글이 한 그룹에 몰려 있을 수 있으므로
    // 그룹마다 limit개씩 읽는다. 모두 읽은 뒤 한 번만 끝내고, 일부 그룹만 실패하면 읽은 만큼 보여준다.
    func fetchRecentArticles(groups: [GroupItem], limit: Int, completion: @escaping (Resource<[RecentArticleItem]>) -> Void) {
        completion(.loading)
        guard let root = FirebaseRef.database() else {
            completion(.error("새로운 소식을 불러오지 못했습니다."))
            return
        }
        guard !groups.isEmpty else {
            completion(.success([]))
            return
        }
        var items: [RecentArticleItem] = []
        var remaining = groups.count
        var failedCount = 0
        let finish: (Error?) -> Void = { error in
            remaining -= 1
            if error != nil {
                failedCount += 1
            }
            guard remaining == 0 else {
                return
            }
            if failedCount == groups.count, let error = error {
                completion(.error(error.localizedDescription))
            } else {
                let latestItems = items
                    .sorted { ($0.article.timestamp ?? .distantPast) > ($1.article.timestamp ?? .distantPast) }
                    .prefix(limit)

                // 댓글 수는 화면에 보일 글만 센다.
                ArticleRemoteDataSource.fetchReplyCounts(latestItems.map { $0.article }, root: root) { articles in
                    completion(.success(zip(latestItems, articles).map { RecentArticleItem(group: $0.group, article: $1) }))
                }
            }
        }

        for group in groups {
            let query = root.child("Articles").child(group.key ?? group.id).queryOrderedByKey().queryLimited(toLast: UInt(limit))

            query.observeSingleEvent(of: .value, with: { snapshot in
                for case let child as DataSnapshot in snapshot.children {
                    if let article = ArticleRemoteDataSource.articleItem(from: child) {
                        items.append(RecentArticleItem(group: group, article: article))
                    }
                }
                finish(nil)
            }, withCancel: { error in
                finish(error)
            })
        }
    }

    // 모든 글의 댓글 수를 센 뒤 한 번만 끝낸다. 조회에 실패한 글은 0으로 둔다.
    private static func fetchReplyCounts(_ articles: [ArticleItem], root: DatabaseReference, completion: @escaping ([ArticleItem]) -> Void) {
        guard !articles.isEmpty else {
            completion([])
            return
        }
        var result = articles
        var remaining = articles.count
        let finish: () -> Void = {
            remaining -= 1
            if remaining == 0 {
                completion(result)
            }
        }

        for (index, article) in articles.enumerated() {
            root.child("Replys").child(article.key ?? article.id).observeSingleEvent(of: .value, with: { snapshot in
                result[index].replyCount = Int(snapshot.childrenCount)
                finish()
            }, withCancel: { _ in
                finish()
            })
        }
    }

    // MARK: - 상세 조회

    func fetchArticle(articleKey: String?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        completion(.loading)
        guard let ref = articleReference(key: articleKey) else {
            completion(.error("게시글을 불러오지 못했습니다."))
            return
        }
        ref.observeSingleEvent(of: .value, with: { snapshot in
            guard let article = ArticleRemoteDataSource.articleItem(from: snapshot) else {
                completion(.error(ArticleRemoteDataSource.deletedMessage))
                return
            }
            completion(.success(article))
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    private static let deletedMessage = "삭제된 게시글입니다."

    private func articleReference(key: String?) -> DatabaseReference? {
        guard let key = key, !key.isEmpty else {
            return nil
        }
        return articlesRef?.child(key)
    }

    // Articles/{groupKey}/{articleKey} → ArticleItem. 댓글 수는 여기에 저장되지 않으므로 0으로 둔다.
    private static func articleItem(from snapshot: DataSnapshot) -> ArticleItem? {
        guard let map = snapshot.value as? [String: Any] else {
            return nil
        }
        let uid = map["uid"] as? String ?? ""
        let youtube = map["youtube"] as? [String: Any]

        return ArticleItem(
            id: snapshot.key,
            key: snapshot.key,
            uid: uid,
            name: map["name"] as? String ?? "",
            title: map["title"] as? String ?? "",
            content: map["content"] as? String ?? "",
            images: map["images"] as? [String] ?? [],
            youtubeId: youtube?["videoId"] as? String,
            // Android는 새로 첨부한 영상의 위치를 -1로 저장한다 — nil로 바꿔 이미지 뒤에 보이게 한다.
            youtubePosition: (youtube?["position"] as? Int).flatMap { $0 >= 0 ? $0 : nil },
            poll: PollItem(dictionary: map["poll"] as? [String: Any]),
            replyCount: 0,
            timestamp: (map["timestamp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) },
            isAuth: !uid.isEmpty && uid == PreferenceManager.shared.user?.uid
        )
    }

    // MARK: - 작성

    // 등록에 실패하면 먼저 올려 둔 이미지는 참조가 없어지므로 지운다.
    func addArticle(title: String, content: String, imageUrls: [String], youtube: YouTubeItem?, poll: PollItem?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        completion(.loading)
        guard let ref = articlesRef?.childByAutoId(),
              let key = ref.key,
              let user = PreferenceManager.shared.user,
              let uid = user.uid else {
            imageUrls.forEach { StorageCleaner.delete($0) }
            completion(.error("게시글 등록에 실패했습니다."))
            return
        }
        let timestamp = Date()
        let youtubePosition = youtube.map { ArticleRemoteDataSource.youtubePosition($0, imageCount: imageUrls.count) }
        var map = ArticleRemoteDataSource.contentMap(title: title, content: content, imageUrls: imageUrls)

        map["uid"] = uid
        map["name"] = user.name ?? ""
        map["timestamp"] = Int64(timestamp.timeIntervalSince1970 * 1000)
        if let youtube = youtube, let position = youtubePosition {
            map["youtube"] = ArticleRemoteDataSource.youtubeMap(youtube, position: position)
        }
        map["poll"] = poll?.dictionary
        ref.setValue(map) { error, _ in
            if let error = error {
                imageUrls.forEach { StorageCleaner.delete($0) }
                completion(.error(error.localizedDescription))
            } else {
                completion(.success(ArticleItem(
                    id: key,
                    key: key,
                    uid: uid,
                    name: user.name ?? "",
                    title: title,
                    content: content,
                    images: imageUrls,
                    youtubeId: youtube?.videoId,
                    youtubePosition: youtubePosition,
                    poll: poll,
                    replyCount: 0,
                    timestamp: timestamp,
                    isAuth: true
                )))
            }
        }
    }

    // 작성/수정이 함께 쓰는 필드. 빈 값은 NSNull로 넘겨 저장하지 않거나(작성) 기존 값을 지운다(수정).
    private static func contentMap(title: String, content: String, imageUrls: [String]) -> [String: Any] {
        [
            "title": title,
            "content": content.isEmpty ? NSNull() as Any : content,
            "images": imageUrls.isEmpty ? NSNull() as Any : imageUrls
        ]
    }

    // 새로 첨부한 영상(-1)은 이미지 뒤에 둔다. 이미지를 빼서 위치가 이미지 수를 넘으면 맨 뒤로 당긴다 —
    // 넘는 값을 저장하면 Android 수정 화면이 목록 범위를 벗어난 위치에 끼워 넣다가 죽는다.
    private static func youtubePosition(_ youtube: YouTubeItem, imageCount: Int) -> Int {
        youtube.position < 0 ? imageCount : min(youtube.position, imageCount)
    }

    // Android YouTubeItem Bean과 같은 6필드.
    private static func youtubeMap(_ youtube: YouTubeItem, position: Int) -> [String: Any] {
        [
            "position": position,
            "videoId": youtube.videoId,
            "publishedAt": youtube.publishedAt,
            "title": youtube.title,
            "thumbnail": youtube.thumbnail,
            "channelTitle": youtube.channelTitle
        ]
    }

    // MARK: - 수정

    // 기존 글을 먼저 읽는다 — 그 사이 삭제된 글을 되살리지 않고, 수정 화면에서 빠진 이미지를 알아내기 위함이다.
    func setArticle(articleKey: String?, title: String, content: String, imageUrls: [String], youtube: YouTubeItem?, poll: PollItem?, completion: @escaping (Resource<ArticleItem>) -> Void) {
        completion(.loading)
        guard let ref = articleReference(key: articleKey) else {
            completion(.error("게시글을 수정하지 못했습니다."))
            return
        }
        ref.observeSingleEvent(of: .value, with: { snapshot in
            guard var article = ArticleRemoteDataSource.articleItem(from: snapshot) else {
                completion(.error(ArticleRemoteDataSource.deletedMessage))
                return
            }
            let oldPoll = article.poll
            let isSamePoll = oldPoll != nil && oldPoll?.createdAt == poll?.createdAt
            let isPollChanged: Bool

            if let oldPoll = oldPoll, let poll = poll, isSamePoll {
                isPollChanged = !oldPoll.hasSameContent(as: poll)
            } else {
                isPollChanged = oldPoll != nil || poll != nil
            }
            // 수정하는 동안 누군가 투표했을 수 있다.
            if isSamePoll, isPollChanged, (oldPoll?.totalVoteCount ?? 0) > 0 {
                completion(.error("이미 투표한 사람이 있어 투표를 수정할 수 없습니다."))
                return
            }
            let oldImageUrls = article.images
            let youtubePosition = youtube.map { ArticleRemoteDataSource.youtubePosition($0, imageCount: imageUrls.count) }
            var updates = ArticleRemoteDataSource.contentMap(title: title, content: content, imageUrls: imageUrls)

            // 수정 화면이 복원한 유튜브에는 videoId와 위치만 있으므로, 같은 영상이면 위치만 갱신한다.
            if let youtube = youtube, let position = youtubePosition {
                if youtube.videoId == article.youtubeId {
                    updates["youtube/position"] = position
                } else {
                    updates["youtube"] = ArticleRemoteDataSource.youtubeMap(youtube, position: position)
                }
            } else {
                updates["youtube"] = NSNull()
            }
            // 투표는 바뀌었을 때만 쓴다 — 그대로 다시 쓰면 그 사이에 들어온 투표가 사라진다.
            if isPollChanged {
                updates["poll"] = poll?.dictionary ?? NSNull()
                article.poll = poll
            }
            article.title = title
            article.content = content
            article.images = imageUrls
            article.youtubeId = youtube?.videoId
            article.youtubePosition = youtubePosition
            ref.updateChildValues(updates) { error, _ in
                if let error = error {
                    completion(.error(error.localizedDescription))
                } else {
                    // 수정이 실제로 반영된 뒤에 지워야 실패 시 파일만 사라지는 일이 없다.
                    oldImageUrls.filter { !imageUrls.contains($0) }.forEach { StorageCleaner.delete($0) }
                    completion(.success(article))
                }
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // MARK: - 삭제

    // 글을 지우고 나면 이미지 목록을 알 수 없으므로 먼저 읽는다. 이미지 목록을 못 읽어도 글 삭제는 진행한다.
    func deleteArticle(articleKey: String?, completion: @escaping (Resource<Bool>) -> Void) {
        completion(.loading)
        guard let ref = articleReference(key: articleKey), let root = FirebaseRef.database() else {
            completion(.error("삭제에 실패했습니다."))
            return
        }
        let remove: ([String]) -> Void = { imageUrls in
            ref.removeValue { error, _ in
                if let error = error {
                    completion(.error(error.localizedDescription))
                } else {
                    if let key = ref.key {
                        root.child("Replys").child(key).removeValue()
                    }
                    imageUrls.forEach { StorageCleaner.delete($0) }
                    completion(.success(true))
                }
            }
        }

        ref.observeSingleEvent(of: .value, with: { snapshot in
            remove(ArticleRemoteDataSource.articleItem(from: snapshot)?.images ?? [])
        }, withCancel: { _ in
            remove([])
        })
    }

    // MARK: - 투표

    // 글에 첨부된 투표를 실시간으로 받는다. 투표가 없거나 지워지면 nil을 넘긴다.
    func observePoll(articleKey: String?, completion: @escaping (Resource<PollItem?>) -> Void) {
        removePollObserver()
        guard let reference = articleReference(key: articleKey)?.child("poll") else {
            return
        }
        pollReference = reference
        pollHandle = reference.observe(.value, with: { snapshot in
            completion(.success(PollItem(dictionary: snapshot.value as? [String: Any])))
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    func removePollObserver() {
        if let pollHandle = pollHandle {
            pollReference?.removeObserver(withHandle: pollHandle)
        }
        pollHandle = nil
    }

    // 가입이 승인된 그룹원(members 값이 true)만 투표할 수 있다. optionIndex가 nil이면 투표를 취소한다.
    func vote(articleKey: String?, pollCreatedAt: Int64, optionIndex: Int?, completion: @escaping (Resource<Int?>) -> Void) {
        completion(.loading)
        guard let pollReference = articleReference(key: articleKey)?.child("poll"),
              let root = FirebaseRef.database(),
              let groupKey = groupKey,
              let uid = PreferenceManager.shared.user?.uid else {
            completion(.error("투표하지 못했습니다."))
            return
        }
        root.child("Groups").child(groupKey).child("members").child(uid).observeSingleEvent(of: .value, with: { snapshot in
            guard snapshot.value as? Bool == true else {
                completion(.error("그룹원만 투표할 수 있습니다."))
                return
            }
            ArticleRemoteDataSource.runVoteTransaction(pollReference: pollReference, uid: uid, pollCreatedAt: pollCreatedAt, optionIndex: optionIndex) { error in
                if let error = error {
                    completion(.error(error.localizedDescription))
                } else {
                    completion(.success(optionIndex))
                }
            }
        }, withCancel: { error in
            completion(.error(error.localizedDescription))
        })
    }

    // 그 사이 글이나 투표가 지워졌으면 votes만 남은 글이 생기지 않도록 트랜잭션으로 확인하고 쓴다.
    private static func runVoteTransaction(pollReference: DatabaseReference, uid: String, pollCreatedAt: Int64, optionIndex: Int?, completion: @escaping (Error?) -> Void) {
        pollReference.runTransactionBlock({ currentData in
            // 서버 값을 받기 전에는 빈 값으로 불리므로 그대로 돌려주면 실제 값으로 다시 불린다
            guard var poll = currentData.value as? [String: Any] else {
                return TransactionResult.success(withValue: currentData)
            }
            guard let pollItem = PollItem(dictionary: poll), pollItem.createdAt == pollCreatedAt, (optionIndex ?? 0) < pollItem.options.count else {
                return TransactionResult.abort()
            }
            var votes = poll["votes"] as? [String: Any] ?? [:]

            votes[uid] = optionIndex
            poll["votes"] = votes
            currentData.value = poll
            return TransactionResult.success(withValue: currentData)
        }, andCompletionBlock: { error, isCommitted, snapshot in
            if let error = error {
                completion(error)
            } else if !isCommitted || snapshot?.exists() != true {
                completion(AppError(message: "투표가 수정되었거나 삭제되었습니다."))
            } else {
                completion(nil)
            }
        })
    }

    // MARK: - 이미지 업로드

    // 이미지 하나를 Firebase Storage에 올리고 다운로드 URL을 돌려준다. CreateArticleViewModel이 여러 장을
    // 동시에 올리므로 파일명은 시각이 아니라 UUID로 만든다(같은 밀리초에 서로 덮어쓰지 않게).
    func uploadImage(_ image: UIImage, completion: @escaping (Result<String, Error>) -> Void) {
        guard FirebaseRef.isConfigured, let uid = Auth.auth().currentUser?.uid else {
            completion(.failure(AppError(message: "이미지를 올리려면 Firebase 로그인이 필요합니다. 다시 로그인해주세요.")))
            return
        }
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            completion(.failure(AppError(message: "이미지 변환에 실패했습니다.")))
            return
        }
        let fileName = UUID().uuidString.replacingOccurrences(of: "-", with: "") + ".jpg"
        let storageReference = Storage.storage().reference(withPath: "article_images").child(uid).child(fileName)
        let metadata = StorageMetadata()

        metadata.contentType = "image/jpeg"
        storageReference.putData(imageData, metadata: metadata) { _, error in
            if let error = error {
                completion(.failure(error))
            } else {
                storageReference.downloadURL { url, error in
                    if let url = url {
                        completion(.success(url.absoluteString))
                    } else {
                        completion(.failure(error ?? AppError(message: "이미지 업로드에 실패했습니다.")))
                    }
                }
            }
        }
    }
}
