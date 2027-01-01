//
//  ProfileView.swift
//  YuMinigroup
//
//  Android activity_profile.xml + ProfileActivity 대응 — 프로필 화면. 드로어 헤더(MainView, Task 9)
//  탭과 Tab4View "프로필" 행(Task 15) 두 진입점이 모두 이 화면을 .fullScreenCover로 띄운다(자체
//  NavigationView + 좌상단 닫기(X) 버튼을 갖는 자기완결형 모달 — CreateArticleView/PictureView와 같은
//  패턴). 드로어 헤더는 DrawerScaffold 바깥에 있어 NavigationLink push 컨텍스트가 없고, Tab4View의
//  "프로필" 행도 이 화면과 짝을 맞추기 위해 NavigationLink 대신 같은 .fullScreenCover를 쓴다.
//
//  아바타 탭 → 앨범(PhotoPicker) 또는 카메라(CameraPicker)로 고른 이미지를 즉시 미리보기로 보여주고, 상단 바의 "적용" 버튼(고른 사진이
//  있을 때만 노출)을 눌러야 실제로 서버에 반영된다 — Android의 "고르기(onCameraActivityResult)"와
//  "반영(옵션 메뉴 action_send → uploadImage(false))" 2단계 그대로.
//
//  배치는 KnuMiniGroup-iOS ProfileViewController와 같다 — #EEEEEE 배경, 흰 정보 카드, 카드 위에 겹치는 프로필 사진.
//  정보 7종(아이디/이름/소속/학번/학년/이메일/연락처)은 값이 nil이거나 빈 문자열이면 "-"로 표시한다(Dto/User.swift
//  전 필드가 Optional String이라 nil-safe 처리가 필수).
//

import SwiftUI

struct ProfileView: View {
    @StateObject private var viewModel = InjectorUtils.provideProfileViewModel()
    @Environment(\.presentationMode) private var presentationMode

    @State private var showPickerDialog = false
    @State private var showPhotoPicker = false
    @State private var showCameraPicker = false

    var body: some View {
        NavigationView {
            ZStack {
                Color(white: 238 / 255)
                    .ignoresSafeArea()

                ScrollView {
                    ZStack(alignment: .top) {
                        infoCard
                            .padding(.top, 70)

                        avatarSection
                            .padding(.top, 20)
                    }
                    .padding(.bottom, 20)
                }
                .disabled(viewModel.state.isLoading)

                if viewModel.state.isLoading {
                    ProgressView()
                }
            }
            .navigationTitle("프로필")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { presentationMode.wrappedValue.dismiss() }) {
                        Image(systemName: "xmark")
                    }
                    .toolbarItemStyle()
                    .accessibilityLabel("닫기")
                }
                // Android 옵션 메뉴 action_send 대응
                ToolbarItem(placement: .navigationBarTrailing) {
                    if viewModel.state.pickedImage != nil {
                        Button("적용", action: viewModel.applyPhoto)
                            .toolbarItemStyle()
                            .disabled(viewModel.state.isLoading)
                    }
                }
            }
            .toast(message: $viewModel.state.message)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear(perform: viewModel.load)
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker(selectionLimit: 1) { images in
                if let image = images.first {
                    viewModel.pickImage(image)
                }
            }
        }
    }

    // Android onProfileImageClick(컨텍스트 메뉴 "앨범"/"카메라") 대응.
    private var avatarSection: some View {
        Button(action: { showPickerDialog = true }) {
            ZStack(alignment: .bottomTrailing) {
                avatarImage
                    .frame(width: 100, height: 100)
                    .background(Color(uiColor: .systemGray5))
                    .clipShape(Circle())

                Image(systemName: "camera.fill")
                    .font(.system(size: 13))
                    .foregroundColorCompat(Color.white)
                    .padding(6)
                    .background(Circle().fill(Color.accentColor))
            }
        }
        .buttonStyle(.plain)
        .confirmationDialog("프로필 이미지 변경", isPresented: $showPickerDialog, titleVisibility: .visible) {
            Button("앨범") {
                showPhotoPicker = true
            }
            // 시뮬레이터처럼 카메라가 없는 기기에서 카메라 화면을 열면 앱이 종료된다.
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("카메라") {
                    showCameraPicker = true
                }
            }
        }
        .fullScreenCover(isPresented: $showCameraPicker) {
            CameraPicker { image in
                viewModel.pickImage(image)
            }
            .ignoresSafeArea()
        }
    }

    // 적용 전에는 고른 사진(pickedImage)을, 그 외에는 저장된 사진을 보여준다.
    @ViewBuilder
    private var avatarImage: some View {
        if let pickedImage = viewModel.state.pickedImage {
            Image(uiImage: pickedImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            RemoteImage(
                urlString: viewModel.state.user?.uid.map(EndPoint.userImage(uid:)),
                placeholder: Image("user_image_view_circle")
            )
            .aspectRatio(contentMode: .fill)
        }
    }

    private var infoCard: some View {
        let user = viewModel.state.user

        return VStack(alignment: .leading, spacing: 0) {
            Group {
                infoRow("아이디", user?.userId)

                caption("기본 정보")
                infoRow("이름", user?.name)
                rowDivider
                infoRow("소속", user?.department)
                rowDivider
                infoRow("학번", user?.number)
                rowDivider
                infoRow("학년", user?.grade)
            }

            Group {
                caption("추가 정보")
                infoRow("이메일", user?.email)
                rowDivider
                infoRow("연락처", user?.phoneNumber)
            }

            visibilitySection

            syncButton
                .padding(.top, 20)
        }
        .padding(.top, 60) // 카드 위에 겹친 프로필 사진의 아래쪽 절반과 여백
        .padding([.horizontal, .bottom], 20)
        .background(Color(uiColor: .systemBackground))
    }

    // 다른 멤버에게 학과와 학번을 보여줄지 정한다. 저장된 값을 읽기 전에는 바꿀 수 없다.
    @ViewBuilder
    private var visibilitySection: some View {
        caption("멤버 정보 공개 설정")

        Group {
            visibilityToggle("학과 공개", isOn: Binding(
                get: { viewModel.state.visibility?.isDepartmentPublic == true },
                set: { viewModel.setDepartmentPublic($0) }
            ))
            rowDivider
            visibilityToggle("학번 공개", isOn: Binding(
                get: { viewModel.state.visibility?.isUserNumberPublic == true },
                set: { viewModel.setUserNumberPublic($0) }
            ))
        }
        .disabled(viewModel.state.visibility == nil)

        Text("소모임의 멤버 정보 창에서 다른 사람에게 보여줄지 정합니다. 학번은 입학년도만 보이며(예: 21학번), 내 프로필에는 항상 표시됩니다.")
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func visibilityToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(SwitchToggleStyle(tint: .accentColor))
            .font(.system(size: 14))
            .frame(height: 44)
    }

    private func infoRow(_ title: String, _ value: String?) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .leading)

            Text(displayValue(value))
                .font(.system(size: 14))
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .frame(height: 35)
    }

    private func caption(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 14, weight: .bold))
            .padding(.bottom, 4)
            .frame(height: 40, alignment: .bottom)
    }

    private var rowDivider: some View {
        Color(uiColor: .systemGray5)
            .frame(height: 0.5)
    }

    private func displayValue(_ value: String?) -> String {
        guard let value = value, !value.isEmpty else {
            return "-"
        }
        return value
    }

    // Android b_sync 대응 — 학교에서 정보를 다시 받아온다.
    private var syncButton: some View {
        Button(action: viewModel.sync) {
            Text("동기화")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Color.accentColor)
                .cornerRadius(4)
        }
    }
}
