//
//  GroupViewModel.swift
//  YuMinigroup
//
//  Android TabHostLayoutFragment(newInstance 인자: admin/grp_id/grp_nm/grp_img/key) 대응 — 그룹 상세
//  화면(GroupView)의 화면 상태만 들고 있는 얇은 VM이다. Android는 액티비티/프래그먼트 인자 번들로
//  그룹 정보를 넘기지만, iOS는 NavigationLink 목적지를 만들 때 GroupMainView가 이미 들고 있는
//  GroupItem 값을 그대로 물려받는다(재조회 없음 — Android도 넘겨받은 인자를 그대로 쓸 뿐 그룹
//  상세를 다시 조회하지 않는 것과 동일).
//
//  headerState는 접히는 헤더의 상태다. 스크롤마다 바뀌므로 @Published로 두지 않는다 — 그러면 매 프레임
//  GroupView와 탭 4개가 통째로 다시 그려진다.
//
//  hasCoverPhoto는 Android "!mGroupImage.contains(share_nophoto)" 분기 그대로("경북대 소모임에는
//  없음" 주석이 달린, 영남대 전용 로직) — true면 커버 사진 모드(그라디언트 스크림), false면
//  로고 모드로 GroupView가 헤더 배경을 분기한다.
//
//  3차 Task 8 — groupItem을 let에서 @Published private(set) var로 바꿨다: SettingsView(그룹 설정)의
//  모임정보 저장이 성공하면 applyGroupUpdate(name:description:joinType:imageURL:)가 name/description_/
//  joinType/(있으면)image만 표적으로 교체한다(members/author 등 나머지 필드는 그대로 — GroupRemoteData
//  Source.finishUpdateGroup의 Firebase 표적 갱신과 동일한 원칙). private(set)이라 GroupView 등
//  바깥에서는 계속 읽기만 가능하고, 쓰기는 이 클래스 안(이 메소드)으로 한정된다. GroupItem이 구조체라
//  각 필드 대입마다 @Published가 별도로 objectWillChange를 보내지만(한 호출에 최대 4번), GroupView가
//  groupItem을 읽는 시점은 다음 재렌더 패스 한 번뿐이라 기능상 문제는 없다.
//  navigationTitle(viewModel.groupItem.name)과 hasCoverPhoto(groupItem.image 기반)가 이 프로퍼티를
//  그대로 읽으므로, 저장 후 헤더 타이틀/커버 사진 분기가 재조회 없이 자동으로 갱신된다.
//

import SwiftUI

final class GroupViewModel: ObservableObject {
    @Published private(set) var groupItem: GroupItem

    // Android res/values/arrays.xml tab_names 배열 그대로(순서 고정: 소식/일정/맴버/설정).
    let tabTitles = ["소식", "일정", "맴버", "설정"]

    @Published var selectedTab = 0

    // Android CollapsingToolbarLayout 200dp에서 툴바 높이 차이(Android 56, iOS 44)를 뺀 값
    let headerState = CollapsingHeaderState(imageHeight: 188, showTabs: true)

    var hasCoverPhoto: Bool {
        // Firebase로 만든 그룹은 커버가 없으면 image가 비어 있다
        !groupItem.image.isEmpty && !groupItem.image.contains("share_nophoto")
    }

    init(groupItem: GroupItem) {
        self.groupItem = groupItem
    }

    // SettingsView(모임정보) 저장 성공 시 Tab4View → GroupView를 거쳐 호출된다(브리프 Step 6). imageURL이
    // nil이면(사용자가 "이미지 없음"을 선택해 새 업로드가 없었던 경우) 기존 image를 그대로 둔다 —
    // GroupRemoteDataSource.updateGroup도 이미지가 없을 때 imageURL: nil을 돌려주는 것과 대응한다.
    func applyGroupUpdate(name: String, description: String, joinType: String, imageURL: String?) {
        groupItem.name = name
        groupItem.description_ = description
        groupItem.joinType = joinType
        if let imageURL = imageURL {
            groupItem.image = imageURL
        }
    }
}
