//
//  ProfileViewModel.swift
//  YuMinigroup
//
//  Android activity.ProfileActivity + viewmodel.ProfileViewModel 대응 — 프로필 조회/사진 변경 상태.
//  LMS가 폐쇄되어 학사정보 동기화(sync)는 없앴다.
//
//  프로필 사진의 URL은 uid로 고정이라 사진을 바꿔도 그대로다. 그래서 적용에 성공하면
//  RemoteImage.replace로 드로어 헤더나 멤버 목록에 이미 떠 있는 사진까지 함께 바꾼다.
//

import UIKit

final class ProfileViewModel: ObservableObject {
    struct State {
        var user: User?
        var pickedImage: UIImage?
        var isLoading = false
        var message: String?
    }

    @Published var state: State

    private let userRepository: UserRepository

    init(userRepository: UserRepository = UserRepository()) {
        self.userRepository = userRepository
        self.state = State(user: PreferenceManager.shared.user)
    }

    // Android ProfileActivity와 같이 로그인할 때 저장한 사용자 정보를 보여준다.
    func load() {
        state.user = PreferenceManager.shared.user
    }

    // Android 컨텍스트 메뉴("앨범")로 고른 이미지 대응 — 적용(applyPhoto) 전까지는 미리보기로만 쓰인다.
    func pickImage(_ image: UIImage) {
        state.pickedImage = image
    }

    // Android bitmapResize(uri, 200)과 같이 200으로 줄여 올린다.
    func applyPhoto() {
        guard !state.isLoading, let image = state.pickedImage else {
            return
        }
        let resized = BitmapUtil.resized(image, maxSize: 200)

        guard let imageData = resized.jpegData(compressionQuality: 0.8) else {
            state.message = "이미지 처리에 실패했습니다."
            return
        }
        userRepository.updateProfileImage(imageData: imageData) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let message):
                self.state.isLoading = false
                self.state.message = message
                self.state.pickedImage = nil
                if let uid = self.state.user?.uid {
                    RemoteImage.replace(resized, for: EndPoint.userImage(uid: uid))
                }
            case .error(let message, _):
                self.state.isLoading = false
                self.state.message = message
            }
        }
    }
}
