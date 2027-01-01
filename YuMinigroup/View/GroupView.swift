//
//  GroupView.swift
//  YuMinigroup
//
//  Android fragment_tab_host_layout.xml + TabHostLayoutFragment 대응 — 그룹 상세 화면의 핵심.
//  200dp CollapsingToolbar(titleEnabled=false라 그룹명은 접혔을 때도 펼쳐졌을 때도 시스템 네비게이션
//  바 타이틀 하나로 고정 — Android가 SupportActionBar 타이틀에 그룹명을 박아두는 것과 동일 발상)
//  위에 4탭(소식/일정/맴버/설정) + 소식/일정 탭에서만 보이는 FAB을 얹는다.
//
//  구조는 ParallaxTabLayout 키트의 Screen/ParallaxTabScreen.swift(read-only 예제 — CollapsingHeader가
//  Task 2에서 일반화되기 전 버전)에서 출발했다. 헤더 높이는 Android 200dp를 그대로 포인트로
//  미러한다(GroupViewModel.headerState).
//
//  헤더는 Android의 커버 사진/로고 2분기(iv_header vs iv_title, "share_nophoto" 포함 여부)를 그대로
//  옮긴다. 커버 사진이 있으면 RemoteImage + 그라디언트(Android bg_gradient와 같은 값),
//  없으면(경북대 소모임에는 없는, 영남대 전용 케이스) accentColor 배경 위에 중앙 로고 — 브랜드 로고
//  에셋이 없어 Splash/LoginView가 이미 쓰고 있는 "graduationcap.fill" SF Symbol 자리표시를 그대로
//  재사용한다(별도 로고 에셋을 새로 만들지 않는다).
//
//  탭 0(소식)은 Task 12부터 Tab1View로, 탭 1(일정)은 Task 13부터 Tab2View로, 탭 2(맴버)는 Task 14부터
//  Tab3View로, 탭 3(설정)은 Task 15부터 Tab4View로 교체됐다 — GroupViewModel은 브리프 지시대로 건드리지
//  않으므로 Tab1ViewModel/Tab2ViewModel/Tab3ViewModel/Tab4ViewModel은 이 화면이 직접 소유하는 별도
//  StateObject다(탭 전환/collapse 같은 범용 UI 상태만 계속 GroupViewModel 몫). Tab2ViewModel은
//  그룹 일정을 읽고 지우는 데 groupKey와 isAdmin이 필요하다. Tab3ViewModel은 groupKey만 필요하다. Tab4ViewModel은 groupItem 전체(isAdmin/id/key)가
//  필요해 Tab1ViewModel처럼 GroupItem을 그대로 받는다. 네 탭 모두 SecondTabScreen 예제와 동일하게
//  ScrollView + CollapsingHeaderSpacer로 구성하고, 활성 탭의 스크롤 위치만 헤더를 움직인다
//  (CollapsingHeaderState 참고).
//
//  탭 3(설정)의 Tab4View는 소모임 탈퇴/폐쇄 성공 시 Tab4ViewModel.didExit를 관찰해 자신의
//  @Environment(\.presentationMode)로 이 화면(GroupView) 자체를 pop한다 — GroupView는 GroupMainView의
//  로컬 NavigationView에 NavigationLink로 push되어 있으므로, 자식 뷰의 dismiss() 호출이 그 push
//  컨텍스트를 그대로 pop한다(GroupView 자체를 수정할 필요가 없는 이유 — Task 15 브리프가 검토를 요구한
//  "GroupView가 dismiss를 스레딩해야 하는지" 질문에 대한 답: 아니다, presentationMode가 환경을 타고
//  내려가는 것만으로 충분하다).
//
//  FAB(탭0)은 Task 17부터 CreateArticleView(.create(group:))를 .fullScreenCover로 띄운다. 작성 성공 시
//  tab1ViewModel.upsert(article)로 소식 탭에 반영하고 헤더를 다시 펼친다(Android appbarLayoutExpand 대응).
//
//  이 화면은 GroupMainView가 만든 로컬 NavigationView 안으로 push되며, PlaceholderView와 마찬가지로
//  자체적으로 navigationBarHiddenCompat()를 걸지 않는다 — 시스템 백 버튼이 자연스럽게 나타나고,
//  그 위에 CollapsingListScaffold 전용 배경/틴트 색만 얹는다(예제 ParallaxTabScreen 로직 그대로).
//
//  3차 Task 8 — Tab4View에 onGroupUpdated: { viewModel.applyGroupUpdate(...) }를 넘긴다. SettingsView가
//  모임정보 저장에 성공하면 이 클로저를 거쳐 GroupViewModel.groupItem의 name/description_/joinType
//  (+이미지 변경 시 image)만 표적으로 바뀌고, 위 navigationTitle(viewModel.groupItem.name)과
//  headerBackground(hasCoverPhoto)가 같은 프로퍼티를 읽고 있어 재조회 없이 자동으로 갱신된다.
//  Tab4ViewModel.groupItem은 이 갱신과 별개로 그대로 둔다(건드리지 않음) — GroupView.init에서 딱 한
//  번 스냅샷으로 받은 상수라 이후 GroupViewModel이 바뀌어도 따라 갱신되지 않지만, Tab4ViewModel이
//  groupItem을 쓰는 곳은 actionLabel/confirmMessage(isAdmin 기반, 소모임 설정 저장으로는 안 바뀜)와
//  leaveOrClose(id/key, 역시 안 바뀜)뿐이라 무해하다 — 유일한 예외는 이 화면(Tab4View)이 "설정" 행을
//  다시 탭했을 때 SettingsView(groupItem: viewModel.groupItem, ...)에 넘어가는 groupItem이 GroupView가
//  아니라 Tab4ViewModel의 스냅샷이라는 점인데, SettingsView의 모임정보 탭은 어차피 fetchGroupSetting으로
//  이름/설명/joinType을 서버에서 다시 읽어와 프리필하므로 그 값 자체는 항상 최신이고, 유일하게 stale할
//  수 있는 건 이미지 프리뷰 소스(existingImageURL = groupItem.image, 서버 재조회 대상이 아님)뿐이다
//  (브리프가 이 정도 재사용을 명시적으로 허용했다 — "joinType 무관").
//

import SwiftUI

struct GroupView: View {
    @StateObject private var viewModel: GroupViewModel

    // 탭 0(소식) 전용 — GroupViewModel과 분리된 별도 StateObject(위 헤더 코멘트 참고).
    @StateObject private var tab1ViewModel: Tab1ViewModel

    // 탭 1(일정) 전용 — 그룹 일정 때문에 groupKey와 isAdmin이 필요하다.
    @StateObject private var tab2ViewModel: Tab2ViewModel

    // 탭 2(맴버) 전용 — 멤버는 Groups/{groupKey}/members에 있으므로 groupKey만 필요하다.
    @StateObject private var tab3ViewModel: Tab3ViewModel

    // 탭 3(설정) 전용 — groupItem 전체(isAdmin/id/key)가 필요하다(Android Tab4Fragment.newInstance의
    // admin/grp_id/key 인자 3개를 GroupItem 하나로 대신 받는다).
    @StateObject private var tab4ViewModel: Tab4ViewModel

    // Task 17 — 탭0 FAB이 여는 게시글 작성 모달의 표시 여부.
    @State private var showCreateArticle = false

    // 탭 1(일정) FAB이 여는 그룹 일정 추가 모달의 표시 여부.
    @State private var showCreateSchedule = false

    // Task 9 — 툴바 채팅 아이콘이 여는 그룹 채팅방(숨김 NavigationLink) 표시 여부.
    @State private var showChat = false

    // 탈퇴/폐쇄로 이 화면을 나갈 때 호출된다(Tab4View가 전달).
    private let onExited: () -> Void

    init(groupItem: GroupItem, onExited: @escaping () -> Void) {
        self.onExited = onExited
        _viewModel = StateObject(wrappedValue: GroupViewModel(groupItem: groupItem))
        _tab1ViewModel = StateObject(wrappedValue: InjectorUtils.provideTab1ViewModel(groupId: groupItem.id, groupKey: groupItem.key))
        _tab2ViewModel = StateObject(wrappedValue: InjectorUtils.provideTab2ViewModel(groupKey: groupItem.key, isAdmin: groupItem.isAdmin))
        _tab3ViewModel = StateObject(wrappedValue: InjectorUtils.provideTab3ViewModel(groupKey: groupItem.key))
        _tab4ViewModel = StateObject(wrappedValue: InjectorUtils.provideTab4ViewModel(groupItem: groupItem))
    }

    var body: some View {
        CollapsingListScaffold(
            title: viewModel.groupItem.name,
            navigationIcon: .back,
            onNavigationClick: {},
            tabTitles: viewModel.tabTitles,
            selectedTab: $viewModel.selectedTab,
            state: viewModel.headerState,
            headerBackground: { headerBackground }
        ) { headerHeight in
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Tab1View(
                        viewModel: tab1ViewModel,
                        headerHeight: headerHeight,
                        isActive: viewModel.selectedTab == 0,
                        onWriteClick: { showCreateArticle = true }
                    )
                    .opacity(viewModel.selectedTab == 0 ? 1 : 0)
                    .allowsHitTesting(viewModel.selectedTab == 0)

                    Tab2View(
                        viewModel: tab2ViewModel,
                        headerHeight: headerHeight,
                        isActive: viewModel.selectedTab == 1
                    )
                    .opacity(viewModel.selectedTab == 1 ? 1 : 0)
                    .allowsHitTesting(viewModel.selectedTab == 1)

                    Tab3View(
                        viewModel: tab3ViewModel,
                        headerHeight: headerHeight,
                        isActive: viewModel.selectedTab == 2
                    )
                    .opacity(viewModel.selectedTab == 2 ? 1 : 0)
                    .allowsHitTesting(viewModel.selectedTab == 2)

                    Tab4View(
                        viewModel: tab4ViewModel,
                        headerHeight: headerHeight,
                        isActive: viewModel.selectedTab == 3,
                        onGroupUpdated: { name, description, joinType, imageURL in
                            viewModel.applyGroupUpdate(name: name, description: description, joinType: joinType, imageURL: imageURL)
                        },
                        onExited: onExited
                    )
                    .opacity(viewModel.selectedTab == 3 ? 1 : 0)
                    .allowsHitTesting(viewModel.selectedTab == 3)
                }

                if viewModel.selectedTab == 0 {
                    FloatingActionButton(action: { showCreateArticle = true })
                        .padding(16)
                } else if viewModel.selectedTab == 1 {
                    FloatingActionButton(action: { showCreateSchedule = true })
                        .padding(16)
                        .fullScreenCover(isPresented: $showCreateSchedule) {
                            CreateScheduleView(groupKey: viewModel.groupItem.key) { startDate in
                                tab2ViewModel.selectMonth(startDate)
                            }
                        }
                }
            }
            .fullScreenCover(isPresented: $showCreateArticle) {
                CreateArticleView(mode: .create(group: viewModel.groupItem)) { article in
                    tab1ViewModel.upsert(article)
                    viewModel.headerState.expand()
                }
            }
        }
        .navigationTitle(viewModel.groupItem.name)
        .navigationBarTitleDisplayMode(.inline)
        .background(GroupNavigationBarStyle(headerState: viewModel.headerState))
        // Task 9 — 툴바 채팅 아이콘. 틴트는 위 GroupNavigationBarStyle을 그대로 따르므로
        // 접힘/펼침 색 전환이 자동 적용된다.
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showChat = true }) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")   // Android action_chat("채팅방") 대응
                }
            }
        }
        .background(
            NavigationLink(isActive: $showChat) {
                ChatView(receiver: viewModel.groupItem.key,   // 그룹 Firebase key — nil이면 ChatView가 안내 표시
                         isGroupChat: true,
                         chatName: viewModel.groupItem.name)
            } label: { EmptyView() }
            .hidden()
        )
    }

    @ViewBuilder
    private var headerBackground: some View {
        if viewModel.hasCoverPhoto {
            // .fill 이미지는 비율에 따라 헤더보다 커져서 그대로 두면 헤더 레이아웃(탭 바 위치·화면 폭)까지 밀어낸다.
            // 크기는 Color.clear가 정하고 이미지는 overlay로 얹어, 투명한 탭 바 뒤까지 헤더만 정확히 채운다.
            Color.clear
                .overlay(
                    RemoteImage(urlString: viewModel.groupItem.image)
                        .aspectRatio(contentMode: .fill)
                )
                .overlay(
                    // bg_gradient.xml: 위 50% 블랙 → 가운데 투명 → 아래 25% 블랙
                    LinearGradient(colors: [.black.opacity(0.5), .clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                )
                .clipped()
        } else {
            ZStack {
                Color.accentColor

                Image(systemName: "graduationcap.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 140, height: 66)
                    .foregroundColorCompat(Color.white)
            }
        }
    }
}

// 헤더가 다 접히면 상단 바를 칠하고, 펼쳐지면 투명하게 한다. 접힘 여부가 바뀔 때만 다시 그린다.
private struct GroupNavigationBarStyle: View {
    let headerState: CollapsingHeaderState

    @State private var isCollapsed = false

    var body: some View {
        Color.clear
            .navigationBarBackgroundColorCompat(isCollapsed ? UIColor(Color.accentColor) : .clear)
            .navigationBarTintColorCompat(isCollapsed ? .white : UIColor(Color.accentColor))
            .onReceive(headerState.$offset) { offset in
                let newValue = offset >= headerState.maxCollapse

                if newValue != isCollapsed {
                    isCollapsed = newValue
                }
            }
    }
}
