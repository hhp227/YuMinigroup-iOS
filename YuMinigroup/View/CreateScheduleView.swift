//
//  CreateScheduleView.swift
//  YuMinigroup
//
//  Android activity.CreateScheduleActivity 대응 — 그룹 일정 추가 화면. CreateArticleView처럼 GroupView가
//  fullScreenCover로 띄운다. 날짜는 일정 탭과 같은 Asia/Seoul 기준으로 고른다.
//

import SwiftUI

struct CreateScheduleView: View {
    @StateObject private var viewModel: CreateScheduleViewModel
    @Environment(\.presentationMode) private var presentationMode

    // 등록한 일정의 시작일을 넘긴다.
    let onCompleted: (Date) -> Void

    init(groupKey: String?, onCompleted: @escaping (Date) -> Void) {
        _viewModel = StateObject(wrappedValue: InjectorUtils.provideCreateScheduleViewModel(groupKey: groupKey))
        self.onCompleted = onCompleted
    }

    var body: some View {
        NavigationView {
            ZStack {
                Form {
                    TextField("일정 내용을 입력하세요.", text: $viewModel.title)
                    DatePicker("시작일", selection: $viewModel.startDate, displayedComponents: .date)
                    DatePicker("종료일", selection: $viewModel.endDate, in: viewModel.startDate..., displayedComponents: .date)
                }
                .environment(\.timeZone, TimeZone(identifier: "Asia/Seoul") ?? .current)

                if viewModel.isLoading {
                    Color.black.opacity(0.05).ignoresSafeArea()
                    ProgressView()
                }
            }
            .navigationTitle("일정 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("취소") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .toolbarItemStyle()
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("전송") {
                        viewModel.send()
                    }
                    .toolbarItemStyle()
                    .disabled(viewModel.isLoading)
                }
            }
            .toast(message: $viewModel.message)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onChange(of: viewModel.isCreated) { isCreated in
            if isCreated {
                onCompleted(viewModel.startDate)
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}
