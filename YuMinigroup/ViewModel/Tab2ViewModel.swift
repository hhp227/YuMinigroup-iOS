//
//  Tab2ViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.Tab2ViewModel 대응 — 일정 탭의 상태. 그룹 일정(Firebase Schedules/{groupKey})과
//  YU 학사일정(EndPoint.schedule)을 함께 보여준다.
//
//  달을 옮길 때마다 ScheduleRepository에서 그 달의 일정을 다시 받는다. Asia/Seoul로 타임존을 고정하는 이유는 학사일정이
//  서버(학교) 로컬 기준이라 기기 타임존과 무관하게 월 경계가 어긋나지 않아야 하기 때문이다.
//

import Foundation

final class Tab2ViewModel: ObservableObject {
    @Published var displayedMonth: Date
    @Published private var groupSchedules: [ScheduleItem] = []
    @Published private var academicSchedules: [ScheduleItem] = []
    @Published private(set) var selectedDate: Date?   // 달력에서 고른 날짜
    @Published var isLoading = false
    @Published var message: String?

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    private let groupKey: String?
    private let isAdmin: Bool
    private let repository: ScheduleRepository

    // 그룹 일정을 학사일정보다 먼저 보여준다.
    var schedules: [ScheduleItem] {
        groupSchedules + academicSchedules
    }

    init(groupKey: String?, isAdmin: Bool, repository: ScheduleRepository = ScheduleRepository()) {
        self.groupKey = groupKey
        self.isAdmin = isAdmin
        self.repository = repository
        displayedMonth = Tab2ViewModel.startOfMonth(Date(), calendar: calendar)
        fetch()
    }

    // Android Tab2Fragment.observeViewModelData()의 getCalendar().observe { fetchDataTask } 대응.
    func fetch() {
        groupSchedules = []
        academicSchedules = []
        fetchGroupSchedules()
        fetchAcademicSchedules()
    }

    // 고른 날짜가 포함된 일정을 목록에서 강조한다. 같은 날짜를 다시 누르면 해제된다.
    func selectDate(_ date: Date) {
        selectedDate = date == selectedDate ? nil : date
    }

    func isIncluded(_ item: ScheduleItem, on date: Date) -> Bool {
        return calendar.compare(item.startDate, to: date, toGranularity: .day) != .orderedDescending
            && calendar.compare(item.endDate ?? item.startDate, to: date, toGranularity: .day) != .orderedAscending
    }

    // 새로 등록한 일정이 보이도록 그 일정이 시작하는 달로 옮긴다.
    func selectMonth(_ date: Date) {
        selectedDate = nil
        displayedMonth = Tab2ViewModel.startOfMonth(date, calendar: calendar)
        fetch()
    }

    // 그룹 일정은 등록한 사람과 그룹장만 지울 수 있다.
    func canRemove(_ item: ScheduleItem) -> Bool {
        let uid = PreferenceManager.shared.user?.uid

        return item.key != nil && (isAdmin || (uid != nil && uid == item.uid))
    }

    func removeSchedule(_ item: ScheduleItem) {
        repository.removeGroupSchedule(groupKey: groupKey, scheduleKey: item.key ?? "") { [weak self] resource in
            switch resource {
            case .loading:
                break
            case .success:
                self?.groupSchedules.removeAll { $0.key == item.key }
            case .error:
                self?.message = "일정을 삭제하지 못했습니다."
            }
        }
    }

    private func fetchGroupSchedules() {
        let targetMonth = displayedMonth

        repository.fetchGroupSchedules(groupKey: groupKey, month: targetMonth) { [weak self] resource in
            // 응답이 도착하기 전 사용자가 이미 다른 달로 넘어갔다면(연타) 그 사이 결과는 버린다.
            if let self = self, self.displayedMonth == targetMonth {
                switch resource {
                case .loading:
                    break
                case .success(let schedules):
                    self.groupSchedules = schedules
                case .error:
                    self.message = "그룹 일정을 불러오지 못했습니다."
                }
            }
        }
    }

    private func fetchAcademicSchedules() {
        let targetMonth = displayedMonth

        repository.fetchSchedules(month: targetMonth) { [weak self] resource in
            if let self = self, self.displayedMonth == targetMonth {
                switch resource {
                case .loading:
                    self.isLoading = true
                case .success(let schedules):
                    self.isLoading = false
                    self.academicSchedules = schedules
                case .error(let message, _):
                    self.isLoading = false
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
        selectedDate = nil
        displayedMonth = Tab2ViewModel.startOfMonth(newMonth, calendar: calendar)
        fetch()
    }

    private static func startOfMonth(_ date: Date, calendar: Calendar) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)

        return calendar.date(from: components) ?? date
    }
}
