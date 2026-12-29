//
//  TimetableRepository.swift
//  YuMinigroup
//
//  Local(모의시간표) + Remote(학기시간표) DataSource를 그대로 위임하는 순수 패스스루 —
//  UnivNoticeRepository/SeatRepository와 동일 경계 계층(스펙 §4.2 "1차 계층 관례").
//

import Foundation

final class TimetableRepository {
    private let local = TimetableLocalDataSource()

    private let remote = TimetableRemoteDataSource()

    func fetchTimetable(completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        local.fetchTimetable(completion: completion)
    }

    func saveTimetable(_ item: TimetableItem, completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        local.saveTimetable(item, completion: completion)
    }

    func deleteTimetable(id: Int, completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        local.deleteTimetable(id: id, completion: completion)
    }

    func fetchSemesterTable(completion: @escaping (Resource<[[String]]>) -> Void) {
        remote.fetchSemesterTable(completion: completion)
    }
}
