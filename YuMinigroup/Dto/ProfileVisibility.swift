//
//  ProfileVisibility.swift
//  YuMinigroup
//
//  Android dto/ProfileVisibility 대응 — 다른 멤버에게 학과와 학번을 보여줄지에 대한 설정.
//  Users/{uid}에 저장하고, 저장한 적이 없으면 공개로 본다.
//

import Foundation

struct ProfileVisibility {
    static let departmentPublicKey = "departmentPublic"

    static let userNumberPublicKey = "userNumberPublic"

    var isDepartmentPublic: Bool

    var isUserNumberPublic: Bool

    init(dictionary: [String: Any]?) {
        self.isDepartmentPublic = dictionary?[ProfileVisibility.departmentPublicKey] as? Bool ?? true
        self.isUserNumberPublic = dictionary?[ProfileVisibility.userNumberPublicKey] as? Bool ?? true
    }

    func toMap() -> [String: Any] {
        return [
            ProfileVisibility.departmentPublicKey: isDepartmentPublic,
            ProfileVisibility.userNumberPublicKey: isUserNumberPublic
        ]
    }
}
