//
//  CreateGroupView.swift
//  YuMinigroup
//
//  Android activity/CreateGroupActivity(activity_create_group.xml) 대응 — 그룹 만들기 화면.
//  GroupMainView가 이미 로컬 NavigationView를 열어 두었으므로(하단 3버튼 바 + emptyBanner 두 진입점
//  모두 그 NavigationView 하위로 push된다) 이 화면 자체는 FindGroupView/RequestView와 동일하게 로컬
//  NavigationView를 새로 열지 않는다 — CreateArticleView(fullScreenCover 모달)와는 다른 경우다.
//
//  카메라/갤러리 선택은 스펙 §4.3·브리프 Step 3 그대로 confirmationDialog 3항목(카메라/갤러리/이미지
//  없음)만 명시하고 "취소"는 시스템이 자동으로 붙여준다(CreateArticleView의 confirmationDialog와 달리
//  이 화면은 Button("취소", role: .cancel)을 직접 추가하지 않는다 — 브리프 지시).
//
//  갤러리 결과와 카메라 결과 모두 BitmapUtil.resized(maxSize: 200)을 거친다 — Android
//  onCameraActivityResult가 갤러리 경로(Uri)에만 bitmapResize(200)를 적용하고 카메라 캡처(썸네일
//  Bitmap)는 그대로 쓰지만, 브리프가 "카메라 썸네일도 통일"하도록 명시적으로 지시했다.
//
//  성공(viewModel.state.created가 non-nil로 바뀜) 시 이 화면 자신을 dismiss(pop)한 뒤 onCreated(group)을
//  부른다 — GroupMainView.handleCreated가 새 그룹의 GroupView push를 담당한다(이 화면은 그 내부 상태를
//  모른다). Task 3(RequestView)의 교훈과 달리 이 화면은 성공 토스트가 스펙에 없으므로(전송중
//  오버레이 → 곧장 새 그룹 화면 진입이 Android 플로우 자체) dismiss를 지연시키지 않는다.
//

import SwiftUI

struct CreateGroupView: View {
    @StateObject private var viewModel = InjectorUtils.provideCreateGroupViewModel()
    @Environment(\.presentationMode) private var presentationMode

    let onCreated: (GroupItem) -> Void

    init(onCreated: @escaping (GroupItem) -> Void) {
        self.onCreated = onCreated
    }

    var body: some View {
        formBody
            .navigationTitle("그룹 만들기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("생성", action: viewModel.createGroup)
                        .toolbarItemStyle()
                        .disabled(viewModel.state.isLoading)
                }
            }
            .toast(message: $viewModel.state.message)
            .onChange(of: viewModel.state.created) { group in
                if let group = group {
                    presentationMode.wrappedValue.dismiss()
                    onCreated(group)
                }
            }
    }

    private var formBody: some View {
        ZStack {
            GroupForm(
                title: $viewModel.title,
                descriptionText: $viewModel.descriptionText,
                isAutoJoin: $viewModel.isAutoJoin,
                image: $viewModel.image,
                message: $viewModel.state.message,
                titleError: viewModel.state.titleError,
                descriptionError: viewModel.state.descriptionError,
                defaultImage: Image("add_photo").resizable()
            )

            if viewModel.state.isLoading {
                progressOverlay
            }
        }
    }

    // rl_progress 대응 — 어두운 배경 위의 흰 상자에 진행 표시와 "전송중..."을 나란히 둔다.
    private var progressOverlay: some View {
        ZStack {
            Color.black.opacity(0.47)
                .ignoresSafeArea()

            HStack(spacing: 20) {
                ProgressView()

                Text("전송중...")
                    .font(.system(size: 18))
            }
            .padding(.leading, 36)
            .padding(.trailing, 60)
            .padding(.vertical, 24)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
        }
    }
}
