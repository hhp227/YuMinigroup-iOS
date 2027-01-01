//
//  UserDialogView.swift
//  YuMinigroup
//
//  Android fragment/UserDialogFragment(fragment_user.xml, 배경 투명 DialogFragment) 대응 — 맴버 그리드
//  탭 시 뜨는 미니 프로필. iOS 15.6 호환을 위해 커스텀 다이얼로그 대신 표준 .sheet로 띄운다(Tab3View가
//  호출부).
//
//  학과, 입학년도, 역할, 가입일은 창을 연 뒤에 읽으며, 모르는 값은 줄째로 숨긴다. 전체 학번, 이메일,
//  전화번호는 본인 동의 없이 공개할 수 없으므로 보여주지 않는다.
//
//  "메시지 보내기" 버튼은 Android UserDialogFragment.onSendClick가 ChatActivity로 바로 연결하는 것과
//  동일하게, 탭하면 onSendMessage()를 호출해 호출부(Tab3View)가 ChatView(1:1)를 push하도록 위임한다.
//  본인 프로필(viewModel.isSelf)이면 Android가 b_send를 GONE 처리하는 것과 같이 버튼 자체를 숨기고
//  "닫기"만 전폭으로 보인다.
//

import SwiftUI

struct UserDialogView: View {
    // 호출부가 다시 그려져도 읽은 정보가 사라지지 않게 창이 직접 들고 있는다.
    @StateObject private var viewModel: UserViewModel
    private let onSendMessage: () -> Void
    @Environment(\.presentationMode) private var presentationMode

    init(member: MemberItem, groupKey: String?, onSendMessage: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: InjectorUtils.provideUserViewModel(member: member, groupKey: groupKey))
        self.onSendMessage = onSendMessage
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            infoRow
            Divider()
            actionBar
        }
    }

    // Android iv_user(배경 이미지) + 반투명 스크림 위 "맴버 정보" 타이틀 대응 — 브랜드 이미지 에셋이
    // 없어 GroupView 헤더 로고 모드와 같은 accentColor 배경을 재사용한다.
    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            Color.accentColor
                .frame(height: 90)

            Text("맴버 정보")
                .font(.headline)
                .foregroundColorCompat(Color.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.47))
        }
    }

    // Android ll_container(iv_profile_image + tv_name + tv_role + tv_school_info + tv_join_date) 대응.
    private var infoRow: some View {
        HStack(alignment: .top, spacing: 8) {
            RemoteImage(urlString: EndPoint.userImage(uid: viewModel.member.uid), placeholder: Image(systemName: "person.crop.circle.fill"))
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(viewModel.member.name)
                        .font(.system(size: 16))

                    if let role = viewModel.memberInfo?.div {
                        Text(role)
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor))
                            .fixedSize()
                    }
                }

                if let schoolInfo = viewModel.memberInfo?.schoolInfo, !schoolInfo.isEmpty {
                    Text(schoolInfo)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                if let joinDate = viewModel.memberInfo?.regDate {
                    Text("\(joinDate) 가입")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(10)
    }

    // Android b_send(본인이면 GONE)/b_close 대응.
    private var actionBar: some View {
        HStack(spacing: 0) {
            if !viewModel.isSelf {
                Button(action: onSendMessage) {
                    Text("메시지 보내기")
                        .font(.system(size: 14))
                        .foregroundColorCompat(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }

                Divider()
            }

            Button(action: { presentationMode.wrappedValue.dismiss() }) {
                Text("닫기")
                    .font(.system(size: 14))
                    .foregroundColorCompat(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
