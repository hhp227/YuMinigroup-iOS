//
//  Tab2View.swift
//  YuMinigroup
//
//  Android fragment/Tab2Fragment(fragment_tab2.xml + header_calendar.xml + schedule_item.xml) 대응 —
//  일정 탭 실제 화면. Tab1View와 같은 탭 바디 계약(viewModel:headerHeight:appBarState:isActive:
//  scrollOffset:)을 채우지만, appBarState는 쓰지 않는다(RefreshableLazyColumn 전용 계약이라
//  Tab1View만 실제로 소비 — 브리프가 명시한 대로 무시 가능한 파라미터).
//
//  Android는 RecyclerView에 헤더(캘린더) + schedule_item을 한 어댑터로 얹는 구조다. 여기서는
//  헤더/아이템을 하나의 ScrollView 안에 SwiftUI로 재구성하고, 그리드의 날짜 밑에 Android처럼 일정
//  유무를 점으로 표시한다(그룹 일정과 학사일정을 색으로 구분).
//
//  월 그리드는 일요일 시작(Android ExtendedCalendarView의 CalendarAdapter도 Calendar.DAY_OF_WEEK
//  1=일요일 기준)으로 7열 LazyVGrid를 구성하고, 요일 헤더 7개 뒤에 이어 붙여 첫 줄이 자연히
//  요일 헤더가 되도록 한다.
//

import SwiftUI

struct Tab2View: View {
    @ObservedObject var viewModel: Tab2ViewModel
    let headerHeight: CGFloat
    let appBarState: CollapsingAppBarState
    let isActive: Bool
    @Binding var scrollOffset: CGFloat

    private let weekdaySymbols = ["일", "월", "화", "수", "목", "금", "토"]
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)

    // Tab2ViewModel과 동일 규칙(Asia/Seoul 고정) — 그리드 정렬/일정 유무 판정에 쓰인다.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                CollapsingHeaderSpacer(isScrollTrackingEnabled: isActive)

                VStack(alignment: .leading, spacing: 0) {
                    calendarGrid
                    Divider()
                    scheduleList
                }
                .padding(.top, headerHeight)
            }
            .coordinateSpace(name: collapsingScrollCoordinateSpace)
            .onPreferenceChange(ScrollOffsetPreferenceKey.self) {
                if isActive && !$0.isNaN {
                    scrollOffset = $0
                }
            }
            .toast(message: $viewModel.message)
            .onChange(of: viewModel.selectedDate) { _ in
                // 고른 날짜가 포함된 첫 일정이 보이지 않을 때만, 달력이 최대한 남도록 보일 만큼만 스크롤한다
                // (anchor를 생략하면 최소한으로 움직이고, 이미 보이면 움직이지 않는다).
                if let item = viewModel.schedules.first(where: isOnSelectedDate) {
                    withAnimation {
                        proxy.scrollTo(scrollID(item))
                    }
                }
            }
        }
    }

    // MARK: - Calendar grid (Android ExtendedCalendarView 대응, 날짜 밑점으로 일정 유무 표시)

    private var calendarGrid: some View {
        VStack(spacing: 12) {
            HStack {
                Button(action: { viewModel.moveMonth(by: -1) }) {
                    Image(systemName: "chevron.left")
                }

                Spacer()

                Text(DateUtil.format(viewModel.displayedMonth, pattern: "yyyy년 M월"))
                    .font(.headline)
                    .foregroundColorCompat(.primary)

                Spacer()

                Button(action: { viewModel.moveMonth(by: 1) }) {
                    Image(systemName: "chevron.right")
                }
            }
            .foregroundColorCompat(Color.accentColor)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }

                ForEach(dayCells) { cell in
                    dayCellView(cell)
                }
            }

            if viewModel.isLoading {
                ProgressView()
                    .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }

    private struct DayCell: Identifiable {
        let id: Int
        let day: Int?
    }

    private var dayCells: [DayCell] {
        guard let range = calendar.range(of: .day, in: .month, for: viewModel.displayedMonth) else {
            return []
        }
        let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: viewModel.displayedMonth)) ?? viewModel.displayedMonth
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth) // 1=일 ... 7=토
        let leadingBlanks = firstWeekday - 1
        var cells = (0..<leadingBlanks).map { DayCell(id: -($0 + 1), day: nil) }

        cells.append(contentsOf: range.map { DayCell(id: $0, day: $0) })
        return cells
    }

    @ViewBuilder
    private func dayCellView(_ cell: DayCell) -> some View {
        if let day = cell.day, let date = date(ofDay: day) {
            let isSelected = date == viewModel.selectedDate

            VStack(spacing: 2) {
                Text("\(day)")
                    .font(.subheadline)
                    .foregroundColorCompat(isSelected ? Color.white : Color.primary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(isSelected ? Color.accentColor : Color.clear))
                // 앞은 그룹 일정(파랑), 뒤는 학사일정(주황) — Android calendar_day_item과 같은 색이다.
                HStack(spacing: 2) {
                    if hasSchedule(on: date, isGroup: true) {
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 5, height: 5)
                    }
                    if hasSchedule(on: date, isGroup: false) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 32)
            .contentShape(Rectangle())
            .onTapGesture {
                viewModel.selectDate(date)
            }
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 32)
        }
    }

    // viewModel.schedules는 이미 displayedMonth로 필터된 목록이므로, 그 목록만 기준으로 밑점을
    // 계산한다(기간 일정은 걸쳐 있는 달마다 밑점을 찍는다).
    // key는 그룹 일정에만 있다.
    private func hasSchedule(on date: Date, isGroup: Bool) -> Bool {
        return viewModel.schedules.contains { ($0.key != nil) == isGroup && viewModel.isIncluded($0, on: date) }
    }

    private func date(ofDay day: Int) -> Date? {
        var components = calendar.dateComponents([.year, .month], from: viewModel.displayedMonth)

        components.day = day
        return calendar.date(from: components)
    }

    // MARK: - Schedule list (Android schedule_item.xml 대응)

    @ViewBuilder
    private var scheduleList: some View {
        if viewModel.schedules.isEmpty {
            if !viewModel.isLoading {
                Text("이번 달 일정이 없습니다")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            }
        } else {
            ForEach(viewModel.schedules) { item in
                if viewModel.canRemove(item) {
                    // 내가 등록했거나 그룹장이면 길게 눌러 삭제할 수 있다.
                    scheduleRow(item)
                        .contentShape(Rectangle())
                        .contextMenu {
                            Button(role: .destructive) {
                                viewModel.removeSchedule(item)
                            } label: {
                                Label("일정 삭제", systemImage: "trash")
                            }
                        }
                } else {
                    scheduleRow(item)
                }
                Divider()
            }
        }
    }

    private func scheduleRow(_ item: ScheduleItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(dateRangeText(item))
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline)
                if item.key != nil {
                    Text("그룹 일정 · \(item.name ?? "")")
                        .font(.caption)
                        .foregroundColorCompat(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(isOnSelectedDate(item) ? Color.accentColor.opacity(0.15) : Color.clear)
        // 자동 스크롤 대상. FAB에 가리지 않고, 스크롤 중 헤더가 접히며 목록이 밀려도(최대 96pt)
        // 행이 화면 안에 남도록 행보다 아래로 넓게 잡는다.
        .background(
            Color.clear
                .padding(.bottom, -120)
                .allowsHitTesting(false)
                .id(scrollID(item))
        )
    }

    // ForEach가 쓰는 item.id와 겹치지 않게 구분한다.
    private func scrollID(_ item: ScheduleItem) -> String {
        return "schedule-\(item.id)"
    }

    // 달력에서 고른 날짜가 포함된 일정이면 배경을 칠해 강조한다.
    private func isOnSelectedDate(_ item: ScheduleItem) -> Bool {
        return viewModel.selectedDate.map { viewModel.isIncluded(item, on: $0) } ?? false
    }

    private func dateRangeText(_ item: ScheduleItem) -> String {
        let start = DateUtil.format(item.startDate, pattern: "MM.dd")

        guard let endDate = item.endDate else {
            return start
        }
        return "\(start) ~ \(DateUtil.format(endDate, pattern: "MM.dd"))"
    }
}
