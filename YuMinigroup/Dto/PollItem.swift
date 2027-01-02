//
//  PollItem.swift
//  YuMinigroup
//
//  Android의 dto.PollItem 대응 — 게시글에 첨부한 투표 (Articles/{groupKey}/{articleKey}/poll)
//

import Foundation

struct PollItem: Codable, Hashable {
    static let minOptionCount = 2

    static let maxOptionCount = 10

    var question: String

    var options: [String]

    var anonymous: Bool

    // 같은 투표인지 구분하는 데 쓴다 (밀리초)
    var createdAt: Int64

    // 투표한 사람의 uid와 고른 항목의 순번
    var votes: [String: Int] = [:]

    init(question: String, options: [String], anonymous: Bool, createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        self.question = question
        self.options = options
        self.anonymous = anonymous
        self.createdAt = createdAt
    }

    init?(dictionary: [String: Any]?) {
        guard let dictionary = dictionary, let options = dictionary["options"] as? [String] else {
            return nil
        }
        self.question = dictionary["question"] as? String ?? ""
        self.options = options
        self.anonymous = dictionary["anonymous"] as? Bool ?? false
        self.createdAt = (dictionary["createdAt"] as? NSNumber)?.int64Value ?? 0
        self.votes = (dictionary["votes"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
    }

    var dictionary: [String: Any] {
        var map: [String: Any] = [
            "question": question,
            "options": options,
            "anonymous": anonymous,
            "createdAt": createdAt
        ]

        if !votes.isEmpty {
            map["votes"] = votes
        }
        return map
    }

    var totalVoteCount: Int {
        return votes.values.filter { options.indices.contains($0) }.count
    }

    // 항목을 고른 사람들의 uid
    func voters(at optionIndex: Int) -> [String] {
        return votes.filter { $0.value == optionIndex }.map { $0.key }
    }

    // 투표하지 않았으면 nil
    func vote(of uid: String?) -> Int? {
        guard let uid = uid, let optionIndex = votes[uid], options.indices.contains(optionIndex) else {
            return nil
        }
        return optionIndex
    }

    func hasSameContent(as other: PollItem) -> Bool {
        return question == other.question && options == other.options && anonymous == other.anonymous
    }

    // 게시글 목록에 보여주는 요약
    var summaryText: String {
        return "\(anonymous ? "익명 투표" : "공개 투표") · 항목 \(options.count)개 · \(totalVoteCount)명 참여"
    }

    // 작성 화면에서 입력한 값 검사. 문제가 없으면 nil
    static func validationMessage(question: String, options: [String]) -> String? {
        if question.isEmpty {
            return "투표 제목을 입력하세요."
        } else if options.count < minOptionCount {
            return "항목을 \(minOptionCount)개 이상 입력하세요."
        } else if Set(options).count != options.count {
            return "같은 항목이 있습니다."
        } else {
            return nil
        }
    }
}
