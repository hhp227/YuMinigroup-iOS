//
//  CreateScheduleViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.CreateScheduleViewModel 대응 — 그룹 일정 등록.
//

import Foundation

final class CreateScheduleViewModel: ObservableObject {
    @Published var title = ""
    @Published var startDate = Date() {
        didSet {
            // 시작일을 종료일 뒤로 옮기면 종료일도 따라간다.
            if endDate < startDate {
                endDate = startDate
            }
        }
    }
    @Published var endDate = Date()
    @Published var isLoading = false
    @Published var isCreated = false
    @Published var message: String?

    private let groupKey: String?
    private let repository: ScheduleRepository

    init(groupKey: String?, repository: ScheduleRepository = ScheduleRepository()) {
        self.groupKey = groupKey
        self.repository = repository
    }

    func send() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            message = "일정 내용을 입력하세요."
        } else if !isLoading {
            repository.addGroupSchedule(groupKey: groupKey, title: trimmed, startDate: startDate, endDate: max(startDate, endDate)) { [weak self] resource in
                switch resource {
                case .loading:
                    self?.isLoading = true
                case .success:
                    self?.isLoading = false
                    self?.isCreated = true
                case .error:
                    self?.isLoading = false
                    self?.message = "일정을 등록하지 못했습니다."
                }
            }
        }
    }
}
