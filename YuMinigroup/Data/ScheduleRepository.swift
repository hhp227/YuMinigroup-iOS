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
}
