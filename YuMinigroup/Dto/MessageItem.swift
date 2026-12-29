//
//  MessageItem.swift
//  YuMinigroup
//
//  Android dto/MessageItem.java 대응 — Firebase Realtime Database "Messages" 노드 한 메시지.
//  Android는 Firebase POJO 매핑(@PropertyName)으로 스냅샷을 디코드하지만, 이 포팅은 다른 Dto들처럼
//  수동 디코드(ChatRemoteDataSource.decode)를 쓴다 — 키 이름은 verbatim으로 동일: from/name/message/
//  type("text"/"image"/"file")/seen(항상 false 기록, 읽음 여부는 Messages/reads에 따로 기록 — ReadStatus)/timestamp(클라이언트 epoch millis).
//  key는 Firebase 노드 자체의 키(pushId)라 스키마 필드가 아니고, id는 그 key를 그대로 반환하는 계산
//  프로퍼티라 저장 프로퍼티가 아니므로 Hashable 합성에서 자동 제외된다(MemberItem과 동일 관례).
//

import UIKit

struct MessageItem: Identifiable, Hashable {
    var id: String { key }
    var key: String            // Firebase pushId — 낙관적 추가도 push 선발급 key 사용(개선 2)
    var from, name, message, type: String
    var seen: Bool             // 항상 false 기록(Android 미러 — 읽음 여부는 ReadStatus)
    var timestamp: Int64       // epoch millis(클라이언트 시각, Android 미러)

    // 이미지 메시지일 때만 있는 Storage 다운로드 URL
    var image: String?

    // 파일 메시지일 때만 있는 Storage 다운로드 URL과 원래 이름, 크기
    var fileUrl: String?

    var fileName: String?

    var fileSize: Int64 = 0

    // 내가 보내는 이미지는 업로드 전부터 기기의 사진으로 보여준다
    var localImage: UIImage?

    var isSending = false

    var isFailed = false
}

extension MessageItem {
    // 채팅 목록, 알림, 이미지와 파일을 모르는 이전 버전 앱에서도 어떤 메시지인지 알 수 있게 본문 앞에 붙인다
    private static let imagePrefix = "[이미지]"

    private static let filePrefix = "[파일]"

    private static let fileHost = "firebasestorage.googleapis.com"

    var isImage: Bool {
        return image != nil || type == "image"
    }

    // 말풍선에 보여줄 글. 이미지 메시지면 앞에 붙인 표시를 뺀다
    var displayMessage: String {
        let text = message

        return isImage && text.hasPrefix(MessageItem.imagePrefix)
            ? text.dropFirst(MessageItem.imagePrefix.count).trimmingCharacters(in: .whitespaces)
            : text
    }

    static func imageMessage(text: String) -> String {
        return "\(imagePrefix) \(text)".trimmingCharacters(in: .whitespaces)
    }

    static func fileMessage(fileName: String) -> String {
        return "\(filePrefix) \(fileName)"
    }

    var isFile: Bool {
        return fileName != nil
    }

    // 글 없이 이미지만 보냈거나 파일이면 말풍선을 숨긴다
    var isBubbleVisible: Bool {
        return !isFile && !(isImage && displayMessage.isEmpty)
    }

    var fileSizeText: String {
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    // 메시지에 적힌 주소는 상대가 쓴 값이므로 우리가 올린 저장소 주소일 때만 연다
    var downloadUrl: URL? {
        let url = fileUrl.flatMap { URL(string: $0) }

        return url?.scheme == "https" && url?.host == MessageItem.fileHost ? url : nil
    }

    var fileOpenMessage: String {
        return "\(fileName ?? "") (\(fileSizeText))\n브라우저에서 파일을 내려받습니다. 모르는 사람이 보낸 파일은 주의해 주세요."
    }
}
