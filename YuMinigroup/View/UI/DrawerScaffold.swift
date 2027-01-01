//
//  DrawerScaffold.swift
//  YuMinigroup
//
//  ParallaxTabLayout iOS 키트(UI/DrawerScaffold.swift) 포팅분(Task 2) — 원본은 샘플 전용 라우트 열거형
//  (.first/.second 두 케이스)과 "FirstFragment"/"SecondFragment" 하드코딩 메뉴 2행 전용이었다.
//  Task 9(MainView)에서 실제 라우트 6행(메인화면/영대소식/시간표/도서관 좌석/순환버스/로그아웃)을
//  붙이며 CollapsingHeader(Task 2, tabTitles: [String] 주입)와 같은 방식으로 일반화한다: 라우트 타입에
//  대한 의존을 완전히 제거하고, 헤더는 뷰 빌더로, 메뉴 항목은 DrawerMenuItem 배열로 주입받는다.
//  DrawerScaffold는 슬라이드 애니메이션/스크림 탭-닫힘/선택 강조/항목 클릭 시 드로어 닫힘이라는
//  "셸" 책임만 지고, 헤더 내용과 메뉴 항목의 의미(라우트 vs 액션)는 전부 호출부(MainView)가 정한다.
//

import SwiftUI

struct DrawerMenuItem: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let isSelected: Bool
    let onSelect: () -> Void
}

struct DrawerScaffold<Header: View, Content: View>: View {
    let menuItems: [DrawerMenuItem]
    let header: () -> Header
    let content: (_ openDrawer: @escaping () -> Void) -> Content

    @State private var isDrawerOpen = false

    // 드로어 패널을 `if isDrawerOpen` 조건부 + .transition(.move) 대신 상시 마운트 + offset
    // 애니메이션으로 유지한다. 조건부 방식은 열 때마다 헤더가 새로 만들어져 RemoteImage(프로필
    // 사진)가 슬라이드 전환 도중 따로 튀어나오고(Mac 실기기 확인 글리치), ZStack 조건부 제거 시
    // 닫힘 애니메이션이 zIndex에 먹혀 뚝 끊기는 문제가 있었다. 상시 마운트면 프로필 이미지가
    // 앱 진입 시점에 미리 로드된 채 패널과 한 몸으로 슬라이드된다.
    // 제네릭 타입엔 static 저장 프로퍼티를 둘 수 없어 계산 프로퍼티로 선언한다.
    private static var drawerWidth: CGFloat { 304 }

    // 드로어는 content와 나란히(ZStack) 두지 않고 overlay로 얹는다. 닫혀 있어도 최소 높이가 580pt쯤이라, 나란히 두면
    // 키보드가 올라와 남은 높이가 그보다 작아질 때 전체가 그만큼 커지면서 가운데로 맞춰져 상단 바가 화면 위로 밀려난다.
    // overlay는 content의 크기와 위치에 영향을 주지 않는다.
    var body: some View {
        content { withAnimation(.easeOut) { isDrawerOpen = true } }
            .disabled(isDrawerOpen)
            .overlay(
                Color.black.opacity(isDrawerOpen ? 0.32 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(isDrawerOpen)
                    .onTapGesture { withAnimation(.easeOut) { isDrawerOpen = false } }
            )
            .overlay(drawer, alignment: .leading)
    }

    private var drawer: some View {
        VStack(alignment: .leading, spacing: 0) {
            header()
            ForEach(menuItems) { item in
                DrawerItem(
                    title: item.title,
                    systemImage: item.systemImage,
                    isSelected: item.isSelected,
                    onClick: {
                        item.onSelect()
                        withAnimation(.easeOut) { isDrawerOpen = false }
                    }
                )
            }
            Spacer()
        }
        .frame(width: DrawerScaffold.drawerWidth)
        .frame(maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .ignoresSafeArea(edges: .top) // 헤더가 상태바 뒤까지 차도록 화면 맨 위에서 시작한다
        // 닫힘 시 노치·곡면 모서리 밖까지 확실히 밀어내도록 폭보다 여유를 더 둔다
        .offset(x: isDrawerOpen ? 0 : -(DrawerScaffold.drawerWidth + 60))
    }
}

private struct DrawerItem: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack {
                Image(systemName: systemImage)
                Text(title)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        }
        .buttonStyle(.plain)
    }
}
