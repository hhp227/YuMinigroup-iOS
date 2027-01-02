//
//  GroupForm.swift
//  YuMinigroup
//
//  그룹 만들기(activity_create_group.xml)와 그룹 설정 "모임정보" 탭(fragment_default_setting.xml)이 함께 쓰는
//  입력 폼 — 그룹이름, 이미지, 그룹 설명, 가입방식. Android의 두 레이아웃이 같은 구성이라 하나로 둔다.
//

import SwiftUI

struct GroupForm<DefaultImage: View>: View {
    @Binding var title: String
    @Binding var descriptionText: String
    @Binding var isAutoJoin: Bool
    @Binding var image: UIImage?
    @Binding var message: String?

    let titleError: String?
    let descriptionError: String?

    // 새로 고른 이미지가 없을 때 보인다. 칸을 채우도록 resizable이어야 한다.
    let defaultImage: DefaultImage

    private enum Field {
        case title
        case description
    }

    @FocusState private var focusedField: Field?

    @State private var showPickerDialog = false
    @State private var showCameraPicker = false
    @State private var showPhotoPicker = false

    var body: some View {
        VStack(spacing: 0) {
            scrollArea

            Divider()

            joinTypeBar
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    // 평소에는 화면에 꽉 차서 스크롤되지 않고, 키보드 때문에 좁아졌을 때만 스크롤된다.
    private var scrollArea: some View {
        GeometryReader { geometry in
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        titleRow

                        Divider()

                        imageArea

                        descriptionArea
                            .id(Field.description)
                    }
                    .frame(minHeight: geometry.size.height)
                }
                .onChange(of: focusedField) { field in
                    // 키보드가 올라와 화면이 줄어든 뒤에 설명 칸이 보이도록 올린다.
                    if field == .description {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            withAnimation {
                                scrollProxy.scrollTo(Field.description, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 그룹이름 (et_title + iv_reset 대응)

    private var titleRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                TextField("그룹이름 입력", text: $title)
                    .font(.system(size: 18))
                    .focused($focusedField, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .description }

                Button(action: { title = "" }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17))
                        .foregroundColor(title.isEmpty ? Color(uiColor: .systemGray3) : .primary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("그룹이름 지우기")
            }
            .padding(10)

            if let titleError = titleError {
                errorText(titleError)
            }
        }
    }

    private func errorText(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundColor(.red)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
    }

    // MARK: - 그룹 이미지 (iv_group_image 275dp + onCreateContextMenu 대응)

    private var imageArea: some View {
        // 이미지는 칸 크기를 정하지 못하게 겹쳐 그린다. 바로 놓으면 원본(add_photo 1400x1040)이나 꽉 채운 크기만큼
        // 화면 전체가 옆으로 벌어진다.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 275)
            .overlay(
                Group {
                    if let image = image {
                        Image(uiImage: image)
                            .resizable()
                    } else {
                        defaultImage
                    }
                }
                .scaledToFill()
            )
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
                showPickerDialog = true
            }
            .confirmationDialog("이미지 선택", isPresented: $showPickerDialog, titleVisibility: .visible) {
                Button("카메라") {
                    showCameraPicker = true
                }
                Button("갤러리") {
                    showPhotoPicker = true
                }
                Button("이미지 없음") {
                    image = nil
                    message = "이미지 없음 선택"
                }
            }
            .fullScreenCover(isPresented: $showCameraPicker) {
                CameraPicker { picked in
                    image = BitmapUtil.resized(picked, maxSize: 200)
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showPhotoPicker) {
                PhotoPicker(selectionLimit: 1) { images in
                    if let first = images.first {
                        image = BitmapUtil.resized(first, maxSize: 200)
                    }
                }
            }
    }

    // MARK: - 그룹 설명 (et_description, weight=1 → flexible 대응)

    private var descriptionArea: some View {
        VStack(alignment: .leading, spacing: 0) {
            // TextEditor는 안쪽에 좌우 5, 위아래 8의 여백이 있어 안내 문구와 시작 위치가 같도록 나머지만 더한다.
            TextEditor(text: $descriptionText)
                .font(.system(size: 16))
                .focused($focusedField, equals: .description)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .frame(minHeight: 120, maxHeight: .infinity)
                // TextEditor는 배경이 불투명해 안내 문구를 뒤에 두면 가려진다.
                .overlay(alignment: .topLeading) {
                    if descriptionText.isEmpty {
                        Text("그룹 설명을 입력하세요.")
                            .font(.system(size: 16))
                            .foregroundColor(Color(uiColor: .placeholderText))
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }

            if let descriptionError = descriptionError {
                errorText(descriptionError)
            }
        }
    }

    // MARK: - 가입방식 (rg_jointype, layout_constraintBottom_toBottomOf="parent" → 하단 고정 대응)

    private var joinTypeBar: some View {
        HStack(spacing: 16) {
            Text("가입방식")
                .font(.system(size: 16))

            joinTypeButton(title: "자동 승인", isSelected: isAutoJoin) {
                isAutoJoin = true
            }
            joinTypeButton(title: "승인 확인", isSelected: !isAutoJoin) {
                isAutoJoin = false
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { focusedField = nil } // 빈 곳을 누르면 키보드를 내린다
    }

    private func joinTypeButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(isSelected ? .accentColor : .secondary)
                Text(title)
                    .font(.system(size: 16))
            }
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
