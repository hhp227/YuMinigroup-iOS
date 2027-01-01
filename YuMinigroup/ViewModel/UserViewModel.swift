//
//  UserViewModel.swift
//  YuMinigroup
//
//  Android viewmodel.UserViewModel 대응 — 멤버 정보 창(UserDialogView). 이름과 사진은 목록에서 받은 member로
//  먼저 보여주고, 학과·입학년도·역할·가입일은 읽는 대로 memberInfo에 채운다.
//

import Foundation

final class UserViewModel: ObservableObject {
    let member: MemberItem

    // 읽기 전에는 nil이다.
    @Published private(set) var memberInfo: MemberItem?

    private let userRepository: UserRepository

    // Android UserViewModel.isAuth() 미러 — 내 정보면 "메시지 보내기"를 숨긴다.
    var isSelf: Bool {
        PreferenceManager.shared.user?.uid == member.uid
    }

    init(member: MemberItem, groupKey: String?, userRepository: UserRepository) {
        self.member = member
        self.userRepository = userRepository
        fetchMemberInfo(groupKey: groupKey)
    }

    private func fetchMemberInfo(groupKey: String?) {
        userRepository.fetchMemberInfo(groupKey: groupKey, uid: member.uid) { [weak self] resource in
            if case .success(let memberInfo) = resource {
                self?.memberInfo = memberInfo
            }
        }
    }
}
