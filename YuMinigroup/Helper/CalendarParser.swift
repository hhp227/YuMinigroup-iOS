//
//  CalendarParser.swift
//  YuMinigroup
//
//  Android viewmodel.Tab2ViewModel의 calData 파싱 대응 — YU 학사일정 페이지(EndPoint.schedule(year:))는
//  1년치 일정을 `var calData = [...]` JSON으로 HTML에 넣어 내려준다. 각 항목에서 startDt/endDt
//  ("yyyy-MM-dd")와 text(제목)만 쓴다.
//

import Foundation

// Android Map<String,String>("date"/"content") 대응 — 시작일/종료일(기간 일정일 때만)/제목.
struct ScheduleItem: Identifiable, Hashable {
    let id = UUID()
    let startDate: Date
    let endDate: Date?
    let title: String
    // 그룹 일정(Schedules/{groupKey}/{key})일 때만 값이 있다
    var key: String?
    var uid: String?
    var name: String?
}

enum CalendarParser {
    // 일정 데이터를 찾지 못하면(페이지 구조 변경 등) nil을 돌려줘 "일정 없음"과 구분한다.
    static func parse(_ html: String) -> [ScheduleItem]? {
        if let regex = try? NSRegularExpression(pattern: "var\\s+calData\\s*=\\s*(\\[.*?\\])\\s*;", options: [.dotMatchesLineSeparators]),
           let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
           let range = Range(match.range(at: 1), in: html),
           let calData = (try? JSONSerialization.jsonObject(with: Data(html[range].utf8))) as? [[String: Any]] {
            return calData.compactMap(makeScheduleItem).sorted { $0.startDate < $1.startDate }
        } else {
            return nil
        }
    }

    private static func makeScheduleItem(_ item: [String: Any]) -> ScheduleItem? {
        if let startDt = item["startDt"] as? String, let startDate = DateUtil.timestamp(from: startDt), let title = item["text"] as? String {
            let endDt = item["endDt"] as? String ?? startDt

            return ScheduleItem(startDate: startDate, endDate: endDt == startDt ? nil : DateUtil.timestamp(from: endDt), title: title)
        } else {
            return nil
        }
    }
}
