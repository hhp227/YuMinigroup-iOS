//
//  ReportHelper.swift
//  YuMinigroup
//
//  게시글·댓글·채팅 신고 (Android helper/ReportHelper 대응).
//  별도 서버가 없으므로 신고 대상 식별 정보를 채운 메일 작성 화면(mailto)을 연다.
//  아동 안전 표준(CSAE) 정책 페이지의 신고 창구와 같은 주소를 쓴다.
//

import UIKit

enum ReportHelper {
    static let reportEmail = "hong227@naver.com"

    // Android의 메일 앱 없음 Toast 문구 — 호출부가 .toast(message:)로 띄운다.
    static let fallbackMessage = "메일 앱이 없습니다. \(reportEmail) 으로 신고 내용을 보내 주세요."

    private static let appName = "영남대 소모임"

    /// - Parameters:
    ///   - target: 신고 대상 종류 (게시글, 댓글, 채팅방)
    ///   - details: 신고 대상을 찾을 수 있는 식별 정보 (줄 단위)
    ///   - onFailure: 메일 앱을 열지 못했을 때 (메인 스레드)
    static func report(target: String, details: String, onFailure: @escaping () -> Void) {
        guard let url = mailtoURL(target: target, details: details) else {
            onFailure()
            return
        }
        UIApplication.shared.open(url) { opened in
            if !opened {
                onFailure()
            }
        }
    }

    private static func mailtoURL(target: String, details: String) -> URL? {
        let subject = "[\(appName)] \(target) 신고"
        let body = """
            신고 사유를 적어 주세요.
            (아동 성착취·학대, 음란물, 괴롭힘, 혐오 표현, 스팸, 개인정보 노출 등)

            사유:\u{20}

            ---- 아래 정보는 지우지 말아 주세요 ----
            신고 대상: \(target)

            """ + details
        var components = URLComponents()

        components.scheme = "mailto"
        components.path = reportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }
}
