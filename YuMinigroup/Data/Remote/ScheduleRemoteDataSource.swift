//
//  ScheduleRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.ScheduleRemoteDataSource 대응 — 선택한 달이 속한 해의 YU 학사일정 페이지를
//  내려받아 그 달에 걸쳐 있는 일정만 고른다(클라이언트 캐싱으로 최적화하지 않음). 페이지 파싱은
//  CalendarParser가 맡는다. 그룹 일정은 Firebase Schedules/{groupKey}에서 읽고 쓴다. 월 비교는 학교 로컬 기준(Asia/Seoul)이다.
//

import Foundation
import FirebaseDatabase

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
                    completion(.success(items.filter { ScheduleRemoteDataSource.isIncluded($0, in: month, calendar: calendar) }))
                } else {
                    completion(.error("학사일정을 불러오지 못했습니다."))
                }
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }

    // 선택한 달에 걸쳐 있는 그룹 일정을 시작일 순으로 가져온다. groupKey가 없거나 Firebase 미구성이면 빈 목록이다.
    func fetchGroupSchedules(groupKey: String?, month: Date, completion: @escaping (Resource<[ScheduleItem]>) -> Void) {
        let calendar = self.calendar

        if let ref = schedulesRef(groupKey: groupKey) {
            completion(.loading)
            ref.observeSingleEvent(of: .value, with: { snapshot in
                let items = snapshot.children.compactMap { ($0 as? DataSnapshot).flatMap(ScheduleRemoteDataSource.makeScheduleItem) }

                completion(.success(items
                    .filter { ScheduleRemoteDataSource.isIncluded($0, in: month, calendar: calendar) }
                    .sorted { $0.startDate < $1.startDate }))
            }, withCancel: { error in
                completion(.error(error.localizedDescription))
            })
        } else {
            completion(.success([]))
        }
    }

    func addGroupSchedule(groupKey: String?, title: String, startDate: Date, endDate: Date, completion: @escaping (Resource<Bool>) -> Void) {
        if let ref = schedulesRef(groupKey: groupKey), let user = PreferenceManager.shared.user, let uid = user.uid {
            let map: [String: Any] = [
                "uid": uid,
                "name": user.name ?? "",
                "content": title,
                "startDate": DateUtil.format(startDate, pattern: "yyyy-MM-dd"),
                "endDate": DateUtil.format(endDate, pattern: "yyyy-MM-dd"),
                "timestamp": Int64(Date().timeIntervalSince1970 * 1000)
            ]

            completion(.loading)
            ref.childByAutoId().setValue(map) { error, _ in
                ScheduleRemoteDataSource.finishWriting(error, completion: completion)
            }
        } else {
            completion(.error("그룹 정보가 없습니다."))
        }
    }

    func removeGroupSchedule(groupKey: String?, scheduleKey: String, completion: @escaping (Resource<Bool>) -> Void) {
        // 빈 경로로 지우면 그룹의 일정이 통째로 지워진다.
        if let ref = schedulesRef(groupKey: groupKey), !scheduleKey.isEmpty {
            completion(.loading)
            ref.child(scheduleKey).removeValue { error, _ in
                ScheduleRemoteDataSource.finishWriting(error, completion: completion)
            }
        } else {
            completion(.error("일정 정보가 없습니다."))
        }
    }

    private func schedulesRef(groupKey: String?) -> DatabaseReference? {
        if let groupKey = groupKey, !groupKey.isEmpty {
            return FirebaseRef.database()?.child("Schedules").child(groupKey)
        } else {
            return nil
        }
    }

    private static func finishWriting(_ error: Error?, completion: @escaping (Resource<Bool>) -> Void) {
        if let error = error {
            completion(.error(error.localizedDescription))
        } else {
            completion(.success(true))
        }
    }

    // 기간 일정은 시작월과 종료월 사이의 모든 달에 나온다.
    private static func isIncluded(_ item: ScheduleItem, in month: Date, calendar: Calendar) -> Bool {
        return calendar.compare(item.startDate, to: month, toGranularity: .month) != .orderedDescending
            && calendar.compare(item.endDate ?? item.startDate, to: month, toGranularity: .month) != .orderedAscending
    }

    private static func makeScheduleItem(_ snapshot: DataSnapshot) -> ScheduleItem? {
        if let map = snapshot.value as? [String: Any],
           let start = map["startDate"] as? String, let startDate = DateUtil.timestamp(from: start) {
            let end = map["endDate"] as? String ?? start

            return ScheduleItem(startDate: startDate,
                                endDate: end == start ? nil : DateUtil.timestamp(from: end),
                                title: map["content"] as? String ?? "",
                                key: snapshot.key,
                                uid: map["uid"] as? String,
                                name: map["name"] as? String)
        } else {
            return nil
        }
    }
}
