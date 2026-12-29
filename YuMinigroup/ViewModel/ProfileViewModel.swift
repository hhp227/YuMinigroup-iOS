//
//  ProfileViewModel.swift
//  YuMinigroup
//
//  Android activity.ProfileActivity + viewmodel.ProfileViewModel 대응 — 프로필 조회/학교 정보
//  동기화/사진 변경 상태.
//
//  프로필 사진의 URL은 uid로 고정이라 사진을 바꿔도 그대로다. 그래서 적용에 성공하면
//  RemoteImage.replace로 드로어 헤더나 멤버 목록에 이미 떠 있는 사진까지 함께 바꾼다.
//

import UIKit

final class ProfileViewModel: ObservableObject {
    struct State {
        var user: User?
        var pickedImage: UIImage?
        var visibility: ProfileVisibility?    // 아직 읽지 못했으면 nil이고, 이때는 설정을 바꿀 수 없다
        var isLoading = false
        var message: String?
    }

    @Published var state: State

    private let profileRepository: ProfileRepository

    init(profileRepository: ProfileRepository = ProfileRepository()) {
        self.profileRepository = profileRepository
        self.state = State(user: profileRepository.user)
        fetchVisibility()
    }

    // Android ProfileActivity와 같이 로그인할 때 저장한 사용자 정보를 보여준다.
    func load() {
        state.user = profileRepository.user
    }

    // Android 컨텍스트 메뉴("앨범")로 고른 이미지 대응 — 적용(applyPhoto) 전까지는 미리보기로만 쓰인다.
    func pickImage(_ image: UIImage) {
        state.pickedImage = image
    }

    // Android ProfileViewModel.sync 대응 — 학교에서 정보를 다시 받아온다.
    func sync() {
        guard !state.isLoading else {
            return
        }
        profileRepository.syncSchoolProfile { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let user):
                self.state.isLoading = false
                self.state.user = user
                self.state.message = "학교 정보를 동기화했습니다."
            case .error(let message, _):
                self.state.isLoading = false
                self.state.message = message
            }
        }
    }

    // Android bitmapResize(uri, 200)과 같이 200으로 줄여 올린다.
    func applyPhoto() {
        guard !state.isLoading, let image = state.pickedImage else {
            return
        }
        let resized = BitmapUtil.resized(image, maxSize: 200)

        profileRepository.uploadProfileImage(resized) { [weak self] resource in
            guard let self = self else {
                return
            }
            switch resource {
            case .loading:
                self.state.isLoading = true
            case .success(let uid):
                self.state.isLoading = false
                self.state.message = "수정되었습니다."
                self.state.pickedImage = nil
                RemoteImage.replace(resized, for: EndPoint.userImage(uid: uid))
            case .error(let message, _):
                self.state.isLoading = false
                self.state.message = message
            }
        }
    }

    func setDepartmentPublic(_ isPublic: Bool) {
        if var visibility = state.visibility {
            visibility.isDepartmentPublic = isPublic
            updateVisibility(visibility)
        }
    }

    func setUserNumberPublic(_ isPublic: Bool) {
        if var visibility = state.visibility {
            visibility.isUserNumberPublic = isPublic
            updateVisibility(visibility)
        }
    }

    private func fetchVisibility() {
        profileRepository.fetchProfileVisibility { [weak self] resource in
            DispatchQueue.main.async {
                switch resource {
                case .loading:
                    break
                case .success(let visibility):
                    self?.state.visibility = visibility
                case .error:
                    self?.state.visibility = nil
                    self?.state.message = "공개 설정을 불러오지 못했습니다."
                }
            }
        }
    }

    // 먼저 화면에 반영하고, 저장하지 못하면 저장되어 있는 값을 다시 읽어 되돌린다
    private func updateVisibility(_ visibility: ProfileVisibility) {
        state.visibility = visibility
        profileRepository.updateProfileVisibility(visibility) { [weak self] resource in
            if case .error = resource {
                self?.state.message = "공개 설정을 저장하지 못했습니다."
                self?.fetchVisibility()
            }
        }
    }
}
