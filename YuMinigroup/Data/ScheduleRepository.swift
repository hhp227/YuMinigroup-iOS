//
//  ScheduleRepository.swift
//  YuMinigroup
//
//  Android data.ScheduleRepository 대응 — ScheduleRemoteDataSource를 그대로 위임하는 순수 패스스루.
//

import Foundation

final class ScheduleRepository {
    private let remote = ScheduleRemoteDataSource()

    func fetchSchedules(month: Date, completion: @escaping (Resource<[ScheduleItem]>) -> Void) {
        remote.fetchSchedules(month: month, completion: completion)
    }

    func fetchGroupSchedules(groupKey: String?, month: Date, completion: @escaping (Resource<[ScheduleItem]>) -> Void) {
        remote.fetchGroupSchedules(groupKey: groupKey, month: month, completion: completion)
    }

    func addGroupSchedule(groupKey: String?, title: String, startDate: Date, endDate: Date, completion: @escaping (Resource<Bool>) -> Void) {
        remote.addGroupSchedule(groupKey: groupKey, title: title, startDate: startDate, endDate: endDate, completion: completion)
    }

    func removeGroupSchedule(groupKey: String?, scheduleKey: String, completion: @escaping (Resource<Bool>) -> Void) {
        remote.removeGroupSchedule(groupKey: groupKey, scheduleKey: scheduleKey, completion: completion)
    }
}
