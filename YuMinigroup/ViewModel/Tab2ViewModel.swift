//
//  Tab2ViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.Tab2ViewModel 대응 — 일정 탭(학사일정 캘린더)의 상태. 그룹 데이터가 아니라
//  YU 학사일정(EndPoint.schedule)을 그대로 보여준다는 점은 Android와 동일하다(GroupView가
//  넘겨주는 groupItem과 무관 — Tab1ViewModel과 달리 groupId/groupKey를 받지 않는다).
//
//  달을 옮길 때마다 ScheduleRepository에서 그 달의 일정을 다시 받는다. Asia/Seoul로 타임존을 고정하는 이유는 학사일정이
//  서버(학교) 로컬 기준이라 기기 타임존과 무관하게 월 경계가 어긋나지 않아야 하기 때문이다.
//

import Foundation

final class Tab2ViewModel: ObservableObject {
    @Published var displayedMonth: Date
    @Published var schedules: [ScheduleItem] = []
    @Published var isLoading = false
    @Published var message: String?

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    private let repository: ScheduleRepository

    init(repository: ScheduleRepository = ScheduleRepository()) {
        self.repository = repository
        displayedMonth = Tab2ViewModel.startOfMonth(Date(), calendar: calendar)
        fetch()
    }

    // Android Tab2Fragment.observeViewModelData()의 getCalendar().observe { fetchDataTask } 대응.
    func fetch() {
        let targetMonth = displayedMonth

        repository.fetchSchedules(month: targetMonth) { [weak self] resource in
            // 응답이 도착하기 전 사용자가 이미 다른 달로 넘어갔다면(연타) 그 사이 결과는 버린다.
            if let self = self, self.displayedMonth == targetMonth {
                switch resource {
                case .loading:
                    self.isLoading = true
                case .success(let schedules):
                    self.isLoading = false
                    self.schedules = schedules
                case .error(let message, _):
                    self.isLoading = false
                    self.schedules = []
                    self.message = message
                }
            }
        }
    }

    // Android Tab2ViewModel.previousMonth/nextMonth(연도 경계에서 12↔1월로 넘어가는 분기 포함) 대응 —
    // Calendar.date(byAdding:)가 그 분기를 흡수한다.
    func moveMonth(by delta: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: delta, to: displayedMonth) else {
            return
        }
        displayedMonth = Tab2ViewModel.startOfMonth(newMonth, calendar: calendar)
        fetch()
    }

    private static func startOfMonth(_ date: Date, calendar: Calendar) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)

        return calendar.date(from: components) ?? date
    }
}
