//
//  ScheduleRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.ScheduleRemoteDataSource 대응 — 선택한 달이 속한 해의 YU 학사일정 페이지를
//  내려받아 그 달에 걸쳐 있는 일정만 고른다(클라이언트 캐싱으로 최적화하지 않음). 페이지 파싱은
//  CalendarParser가 맡는다. 월 비교는 학교 로컬 기준(Asia/Seoul)이다.
//

import Foundation

final class ScheduleRemoteDataSource {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    func fetchSchedules(month: Date, completion: @escaping (Resource<[ScheduleItem]>) -> Void) {
        let calendar = self.calendar

        completion(.loading)
        HttpClient.request(EndPoint.schedule(year: calendar.component(.year, from: month))) { result in
            switch result {
            case .success(let body):
                if let items = CalendarParser.parse(body) {
                    // 기간 일정은 시작월과 종료월 사이의 모든 달에 나온다
                    completion(.success(items.filter {
                        calendar.compare($0.startDate, to: month, toGranularity: .month) != .orderedDescending
                            && calendar.compare($0.endDate ?? $0.startDate, to: month, toGranularity: .month) != .orderedAscending
                    }))
                } else {
                    completion(.error("학사일정을 불러오지 못했습니다."))
                }
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }
}
