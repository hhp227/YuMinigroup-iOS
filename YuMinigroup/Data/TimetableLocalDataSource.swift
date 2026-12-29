//
//  TimetableLocalDataSource.swift
//  YuMinigroup
//
//  Android data.local.TimetableLocalDataSource(SQLite, timetable.db) 대응 — 모의시간표를 UserDefaults 키
//  "mock_timetable_items"에 JSON [TimetableItem] 배열로 저장한다. 추가/수정/삭제는 모두 저장 후의
//  전체 목록을 돌려준다(Android와 동일).
//
//  디코딩 실패(저장된 JSON이 스키마와 안 맞는 등)는 크래시 대신 빈 목록으로 강등한다(try!/fatalError 금지).
//

import Foundation

final class TimetableLocalDataSource {
    private static let storageKey = "mock_timetable_items"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func fetchTimetable(completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        completion(.loading)
        completion(.success(load()))
    }

    // Android addTimetable/updateTimetable 대응 — 같은 id가 있으면 교체하고 없으면 추가한다.
    func saveTimetable(_ item: TimetableItem, completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        completion(.loading)
        store(load().filter { $0.id != item.id } + [item], completion: completion)
    }

    func deleteTimetable(id: Int, completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        completion(.loading)
        store(load().filter { $0.id != id }, completion: completion)
    }

    private func load() -> [TimetableItem] {
        guard let data = defaults.data(forKey: TimetableLocalDataSource.storageKey),
              let items = try? JSONDecoder().decode([TimetableItem].self, from: data) else {
            return []
        }
        return items
    }

    private func store(_ items: [TimetableItem], completion: @escaping (Resource<[TimetableItem]>) -> Void) {
        do {
            defaults.set(try JSONEncoder().encode(items), forKey: TimetableLocalDataSource.storageKey)
            completion(.success(items))
        } catch {
            completion(.error(error.localizedDescription))
        }
    }
}
