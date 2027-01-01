//
//  GroupMainView.swift
//  YuMinigroup
//
//  Android fragment_group_main.xml + GroupMainFragment 대응 — 상단 바(메인화면, 햄버거가 드로어를 연다)
//  바로 아래 3버튼 바(Android BottomNavigationView가 실제로는 툴바 바로 밑, 그리드 위에 배치되는 것과
//  동일한 위치 — 이름과 달리 화면 맨 아래가 아니다), 그 아래 2열 그리드. 그룹이 홀수면 마지막 칸은
//  네이티브 광고이고, 가입한 그룹이 없으면 안내 배너 아래에 인기 모임을 보인다(GroupGridAdapter 대응).
//
//  그룹 셀 탭은 Task 11(GroupView)로 이어진다 — NavigationLink destination을 그룹 이름을 받던
//  플레이스홀더 화면에서 GroupView(groupItem: group)로 교체했다. 하단 3버튼은 Task 4(2차)에서
//  "그룹찾기"/"가입신청중 그룹"이 FindGroupView/RequestView로, Task 6(2차)에서 "그룹 만들기"가
//  CreateGroupView로 교체됐다 — bottomButton을 제네릭 destination 클로저로 바꿔 버튼마다 다른 화면을
//  push한다.
//
//  NavigationLink를 쓰려면 NavigationView 조상이 필요한데(iOS 15.6 타깃, NavigationStack 미사용),
//  MainView/DrawerScaffold 트리에는 NavigationView가 없으므로 이 화면 자체에 로컬 NavigationView를
//  둔다. 상단 바는 시스템 네비게이션 바다(drawerToolbar).
//
//  Task 6: 그룹 생성 성공 시 CreateGroupView는 자기 자신을 dismiss(pop)한 뒤 onCreated(group)만
//  부른다(그 화면은 GroupMain의 내부 상태를 모른다) — 새 그룹 GroupView로의 push는 여기
//  handleCreated가 담당한다. pop과 push를 같은 프레임에서 연달아 실행하면 두 네비게이션 애니메이션이
//  경합해 화면이 깨지므로(Android는 CreateGroupActivity.finish() 직후 GroupActivity를 여는 것이라
//  이 문제가 없다 — Activity 전환은 애니메이션이 서로 안 겹친다), pop 애니메이션(표준 0.35초 내외)이
//  끝날 시간을 벌어준 뒤 push한다. NavigationLink(isActive:)로 숨김 링크를 하나 두고
//  createdGroup/isCreatedGroupActive를 이 화면이 들고 있다가 지연 후 활성화하는 방식이다.
//

//  가입한 그룹이 있으면 그리드 아래에 "새로운 소식"(가입한 그룹들의 최근 글)과 "이런 모임은 어때요?"(추천
//  모임)를 보인다. 추천 모임이나 인기 모임을 누르면 FindGroupView와 같은 GroupInfoDialogView를 이 화면 위에 띄운다 —
//  GroupInfoViewModel을 @State로 들고 있는 이유는 FindGroupView.swift 헤더 코멘트 참고.
//

import SwiftUI

struct GroupMainView: View {
    @StateObject private var viewModel = InjectorUtils.provideGroupMainViewModel()
    @StateObject private var notificationViewModel = InjectorUtils.provideNotificationViewModel()

    let onMenuClick: () -> Void

    @State private var createdGroup: GroupItem?
    @State private var isCreatedGroupActive = false
    @State private var isNotificationActive = false
    @State private var selectedInfoViewModel: GroupInfoViewModel?

    private static let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    // 섹션 간격은 KnuMiniGroup-iOS 메인화면(Android group_grid_*.xml을 옮긴 값)과 같게 맞춘다.
    private static let titleHeight: CGFloat = 35 // 첫 섹션(가입중인 그룹, 인기 모임)의 타이틀
    private static let sectionHeaderHeight: CGFloat = 44 // 이어지는 섹션(새로운 소식, 추천 모임)의 타이틀

    var body: some View {
        ZStack {
            NavigationView {
                ZStack {
                    VStack(spacing: 0) {
                        bottomButtonBar

                        ZStack {
                            ScrollView {
                                // 간격을 지정하지 않으면 섹션 사이에 시스템 기본 간격이 끼어든다.
                                VStack(spacing: 0) {
                                    if viewModel.state.groups.isEmpty && !viewModel.state.isLoading {
                                        emptyBanner
                                        popularGroupSection
                                    } else {
                                        if !viewModel.state.groups.isEmpty {
                                            sectionTitle("가입중인 그룹")
                                                .padding(.bottom, 8)
                                                .frame(height: GroupMainView.titleHeight, alignment: .bottom)
                                        }

                                        LazyVGrid(columns: GroupMainView.columns, spacing: 14) {
                                            ForEach(viewModel.state.groups, id: \.key) { group in
                                                NavigationLink(destination: GroupView(groupItem: group, onExited: handleExited)) {
                                                    GroupGridCell(group: group)
                                                }
                                                .buttonStyle(.plain)
                                            }

                                            if viewModel.state.hasAdvertisement {
                                                NativeAdCell(nativeAd: viewModel.state.nativeAd)
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)

                                        if !viewModel.state.groups.isEmpty {
                                            recentArticleSection
                                            recommendedGroupSection
                                        }
                                    }
                                }
                            }
                            .refreshable {
                                viewModel.fetchGroups()
                            }

                            if viewModel.state.isLoading && viewModel.state.groups.isEmpty {
                                ProgressView()
                            }
                        }
                    }

                    // 그룹 생성 직후 새 그룹 GroupView로 이동하는 숨김 링크(헤더 코멘트 참고).
                    NavigationLink(isActive: $isCreatedGroupActive) {
                        if let createdGroup = createdGroup {
                            GroupView(groupItem: createdGroup, onExited: handleExited)
                        }
                    } label: {
                        EmptyView()
                    }
                    .hidden()

                    NavigationLink(isActive: $isNotificationActive) {
                        NotificationView()
                    } label: {
                        EmptyView()
                    }
                    .hidden()
                }
                .drawerToolbar(title: "메인화면", onMenuClick: onMenuClick)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        notificationButton
                    }
                }
                .onAppear {
                    // 그룹/게시글 화면에서 돌아왔을 때 새 글과 댓글 수를 반영한다. 첫 진입에는 그룹이 비어 있어 아무것도 하지 않는다.
                    viewModel.fetchRecentArticles()
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())

            // 상단 바까지 어둡게 덮도록 NavigationView 바깥에 둔다.
            if let infoViewModel = selectedInfoViewModel {
                groupInfoDialog(infoViewModel)
            }
        }
        .toast(message: $viewModel.state.message)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(.accentColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 15)
            .accessibilityAddTraits(.isHeader)
    }

    // Android group_grid_feed.xml 대응.
    @ViewBuilder
    private var recentArticleSection: some View {
        if let items = viewModel.state.recentArticles, !items.isEmpty {
            VStack(spacing: 0) {
                sectionTitle("새로운 소식")
                    .frame(height: GroupMainView.sectionHeaderHeight)

                VStack(spacing: 0) {
                    ForEach(items) { item in
                        // 변경 사항은 돌아올 때 onAppear가 다시 읽으므로 콜백은 비워 둔다.
                        NavigationLink(destination: ArticleView(
                            article: item.article,
                            groupId: item.group.id,
                            groupKey: item.group.key,
                            onDeleted: { _ in },
                            onUpdated: { _ in }
                        )) {
                            RecentArticleRow(item: item)
                        }
                        .buttonStyle(.plain)

                        if item.id != items.last?.id {
                            Divider()
                        }
                    }
                }
                .background(Color(uiColor: .systemBackground))
                .cornerRadius(4)
                .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 10)
            }
        }
    }

    // Android group_grid_recommend.xml 대응.
    @ViewBuilder
    private var recommendedGroupSection: some View {
        if !viewModel.state.recommendedGroups.isEmpty {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    sectionTitle("이런 모임은 어때요?")

                    NavigationLink(destination: FindGroupView(onJoined: viewModel.fetchGroups)) {
                        Text("더보기")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 15)
                            .frame(height: GroupMainView.sectionHeaderHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                groupPager(viewModel.state.recommendedGroups) { group, width in
                    Button(action: {
                        selectedInfoViewModel = InjectorUtils.provideGroupInfoViewModel(group: group, buttonType: .request)
                    }) {
                        RecommendedGroupCell(group: group, width: width)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // Android group_grid_view_pager.xml 대응 — 가입한 그룹이 없을 때의 인기 모임.
    // 가입 신청중인 그룹도 있으므로 그때는 신청을 취소할 수 있게 한다.
    @ViewBuilder
    private var popularGroupSection: some View {
        if !viewModel.state.popularGroups.isEmpty {
            VStack(spacing: 0) {
                sectionTitle("인기 모임")
                    .frame(height: GroupMainView.titleHeight)
                    .padding(.bottom, 10)

                groupPager(viewModel.state.popularGroups) { group, width in
                    Button(action: {
                        selectedInfoViewModel = InjectorUtils.provideGroupInfoViewModel(group: group, buttonType: viewModel.isPending(group) ? .cancel : .request)
                    }) {
                        RecommendedGroupCell(group: group, width: width)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // 다음 카드가 살짝 보이도록 화면보다 좁은 카드를 한 장씩 넘긴다.
    private func groupPager<Card: View>(_ groups: [GroupItem], @ViewBuilder card: @escaping (GroupItem, CGFloat) -> Card) -> some View {
        GeometryReader { proxy in
            CardPager(ids: groups.map { AnyHashable($0.key) }, width: proxy.size.width) { cardWidth in
                ForEach(groups, id: \.key) { group in
                    card(group, cardWidth)
                }
            }
        }
        .frame(height: CardPagerLayout.height)
        .padding(.bottom, 14)
    }

    private func groupInfoDialog(_ infoViewModel: GroupInfoViewModel) -> some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { selectedInfoViewModel = nil }

            GroupInfoDialogView(
                viewModel: infoViewModel,
                onClose: { selectedInfoViewModel = nil },
                onMessage: { message in viewModel.state.message = message },
                onCompleted: { _ in
                    selectedInfoViewModel = nil
                    viewModel.fetchGroups()
                }
            )
            .padding(.horizontal, 32)
        }
    }

    // Android 툴바 우측 알림 아이콘(notification_action_view.xml) 대응 — 안 읽은 알림이 있으면 채운 종 + 점.
    private var notificationButton: some View {
        let hasUnread = notificationViewModel.state.hasUnread

        return Button(action: { isNotificationActive = true }) {
            Image(systemName: hasUnread ? "bell.fill" : "bell")
                .font(.system(size: 17))
                .imageScale(.large) // KnuMiniGroup-iOS의 시스템 버튼(UIButton)이 심볼을 그리는 크기
                .frame(width: 44, height: 44, alignment: .trailing)
                .overlay(alignment: .trailing) {
                    // 점의 중심은 오른쪽 끝에서 2, 가운데에서 위로 8 떨어진 곳이다(KnuMiniGroup-iOS와 같은 값).
                    if hasUnread {
                        Circle()
                            .fill(Color.yellow)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.accentColor, lineWidth: 1))
                            .offset(x: 3, y: -8)
                    }
                }
                .contentShape(Rectangle())
        }
        .toolbarItemStyle()
        .accessibilityLabel("알림")
        .accessibilityValue(hasUnread ? "읽지 않은 알림 있음" : "")
    }

    // CreateGroupView.onCreated 콜백 — 목록 새로고침 + 지연 후 새 그룹 화면 push(헤더 코멘트 참고).
    private func handleCreated(_ group: GroupItem) {
        viewModel.fetchGroups()
        createdGroup = group
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            isCreatedGroupActive = true
        }
    }

    // 탈퇴/폐쇄 후 목록 새로고침 — pop 애니메이션 중에 셀(NavigationLink)이 사라지지 않도록 끝난 뒤에 한다.
    private func handleExited() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            viewModel.fetchGroups()
        }
    }

    // Android BottomNavigationView(navigation_find/navigation_request/navigation_create) 대응.
    // 높이·아이콘·글자 크기는 KnuMiniGroup-iOS 메인화면의 탭 바와 같게 맞춘다.
    private var bottomButtonBar: some View {
        HStack(spacing: 0) {
            bottomButton(title: "그룹찾기", systemImage: "magnifyingglass") {
                FindGroupView(onJoined: viewModel.fetchGroups)
            }
            bottomButton(title: "가입신청중 그룹", systemImage: "person.2.fill") {
                RequestView()
            }
            bottomButton(title: "그룹 만들기", systemImage: "plus") {
                CreateGroupView(onCreated: handleCreated)
            }
        }
        .frame(height: 63)
        .background(Color(uiColor: .systemBackground))
    }

    // destination을 제네릭 클로저로 받아 버튼마다 다른 화면을 push한다(브리프 Step4 시그니처).
    private func bottomButton<Destination: View>(title: String, systemImage: String,
                                                  @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 17))
                    .imageScale(.large)
                    .frame(height: 24) // 아이콘마다 높이가 달라도 글자 줄을 맞춘다
                Text(title)
                    .font(.system(size: 12))
                    .lineLimit(1)
            }
            .foregroundColor(Color(uiColor: .gray))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // Android 빈 상태 페이저(b_find/b_create) 대응 — 그룹 찾기/그룹 생성으로 바로 이어지는 버튼 2개.
    private var emptyBanner: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3")
                .font(.system(size: 36))
                .foregroundColor(.secondary)
            Text("가입한 그룹이 없습니다")
                .foregroundColor(.secondary)

            HStack(spacing: 12) {
                NavigationLink(destination: FindGroupView(onJoined: viewModel.fetchGroups)) {
                    Text("그룹 찾기")
                }
                .buttonStyle(.borderedProminent)

                NavigationLink(destination: CreateGroupView(onCreated: handleCreated)) {
                    Text("그룹 생성")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
        .padding(.bottom, 20)
    }
}

private struct GroupGridCell: View {
    let group: GroupItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RemoteImage(urlString: group.image)
                .aspectRatio(contentMode: .fill)
                // 높이만 정하면 가로로 긴 사진이 칸보다 넓어져 카드가 좌우 여백을 넘는다. 폭은 칸에 맞추고 넘치는 부분은 자른다.
                .frame(minWidth: 0, maxWidth: .infinity)
                .frame(height: 100)
                .clipped()

            Text(group.name)
                .font(.system(size: 15))
                .foregroundColor(Color(red: 0.3, green: 0.3, blue: 0.3))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading)

            // 멤버 수를 모르면 자리만 유지해 같은 줄 카드의 높이를 맞춘다.
            Text("멤버 \(group.approvedMemberCount)명")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 2)
                .padding(.bottom, 10)
                .opacity(group.approvedMemberCount > 0 ? 1 : 0)
                .accessibilityHidden(group.approvedMemberCount <= 0)
        }
        .background(Color(uiColor: .systemBackground))
        .cornerRadius(4)
        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
        // 잘린 사진의 보이지 않는 부분이 옆 카드의 터치를 가로채지 않도록 한다.
        .contentShape(Rectangle())
    }
}
