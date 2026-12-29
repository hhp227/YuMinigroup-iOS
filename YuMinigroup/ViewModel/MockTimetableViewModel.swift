//
//  MockTimetableViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.MockTimeTableViewModel 대응 — 로컬 전용 모의시간표(스펙 §4.2). 저장은
//  TimetableRepository → TimetableLocalDataSource가 맡고, 이 VM은 화면 상태만 들고 있는다.
//
//  items를 id(0~49)를 키로 하는 딕셔너리로 노출해 셀이 자기 id로 바로 항목을 찾게 한다.
//  Dictionary 구성은 uniquingKeysWith로 중복 id를 방어해 표준 라이브러리의 fatal trap을 피한다.
//

import Foundation

final class MockTimetableViewModel: ObservableObject {
    struct State {
        var items: [Int: TimetableItem] = [:]
        var isLoading = false
        var message: String?
    }

    @Published var state = State()

    private let repository: TimetableRepository

    init(repository: TimetableRepository = TimetableRepository()) {
        self.repository = repository
        repository.fetchTimetable { [weak self] in self?.handle($0) }
    }

    // 다이얼로그의 저장/수정 버튼 대응 — 신규/기존 모두 upsert 한 경로로 처리한다.
    func save(id: Int, subject: String, classroom: String) {
        repository.saveTimetable(TimetableItem(id: id, subject: subject, classroom: classroom)) { [weak self] in self?.handle($0) }
    }

    // 다이얼로그의 삭제 버튼 대응.
    func delete(id: Int) {
        repository.deleteTimetable(id: id) { [weak self] in self?.handle($0) }
    }

    private func handle(_ resource: Resource<[TimetableItem]>) {
        switch resource {
        case .loading:
            state.isLoading = true
        case .success(let items):
            state.isLoading = false
            state.items = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        case .error(let message, _):
            state.isLoading = false
            state.message = message
        }
    }
}
