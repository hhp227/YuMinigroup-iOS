//
//  InjectorUtils.swift
//  YuMinigroup
//
//  Android의 helper.InjectorUtils 대응 — ViewModel에 필요한 Repository를 만들어 넣어준다.
//  DataSource가 페이지 위치, 그룹 키, 리스너를 가지고 있어 화면끼리 섞이지 않도록
//  Repository는 공유하지 않고 매번 새로 만든다.
//

import Foundation

enum InjectorUtils {
    static func provideArticleViewModel(
        article: ArticleItem,
        groupKey: String?,
        onDeleted: @escaping (ArticleItem) -> Void,
        onUpdated: @escaping (ArticleItem) -> Void
    ) -> ArticleViewModel {
        ArticleViewModel(
            article: article,
            onDeleted: onDeleted,
            onUpdated: onUpdated,
            articleRepository: ArticleRepository(groupKey: groupKey),
            replyRepository: ReplyRepository(articleKey: article.key),
            userRepository: UserRepository()
        )
    }

    static func provideChatListViewModel() -> ChatListViewModel {
        ChatListViewModel(repository: ChatRepository())
    }

    static func provideChatViewModel(receiver: String?, isGroupChat: Bool, chatName: String) -> ChatViewModel {
        ChatViewModel(
            receiver: receiver,
            isGroupChat: isGroupChat,
            chatName: chatName,
            repository: ChatRepository(),
            imageRepository: ImageRepository(),
            fileRepository: FileRepository(),
            notificationRepository: NotificationRepository()
        )
    }

    static func provideCreateArticleViewModel(mode: CreateArticleMode) -> CreateArticleViewModel {
        let groupKey: String?

        switch mode {
        case .create(let group), .edit(let group, _):
            groupKey = group.key
        }
        return CreateArticleViewModel(mode: mode, articleRepository: ArticleRepository(groupKey: groupKey))
    }

    static func provideCreateGroupViewModel() -> CreateGroupViewModel {
        CreateGroupViewModel(repository: GroupRepository())
    }

    static func provideCreateScheduleViewModel(groupKey: String?) -> CreateScheduleViewModel {
        CreateScheduleViewModel(groupKey: groupKey, repository: ScheduleRepository())
    }

    static func provideDefaultSettingViewModel(groupKey: String?, existingImageURL: String?) -> DefaultSettingViewModel {
        DefaultSettingViewModel(groupKey: groupKey, existingImageURL: existingImageURL, repository: GroupRepository())
    }

    static func provideFindGroupViewModel() -> FindGroupViewModel {
        FindGroupViewModel(repository: GroupRepository())
    }

    static func provideGroupInfoViewModel(group: GroupItem, buttonType: GroupInfoViewModel.ButtonType) -> GroupInfoViewModel {
        GroupInfoViewModel(group: group, buttonType: buttonType, repository: GroupRepository(), userRepository: UserRepository())
    }

    static func provideGroupMainViewModel() -> GroupMainViewModel {
        GroupMainViewModel(
            groupRepository: GroupRepository(),
            articleRepository: ArticleRepository(),
            nativeAdRepository: NativeAdRepository()
        )
    }

    static func provideLoginViewModel() -> LoginViewModel {
        LoginViewModel(authRepository: AuthRepository())
    }

    static func provideMainViewModel() -> MainViewModel {
        MainViewModel(authRepository: AuthRepository(), appUpdateRepository: AppUpdateRepository())
    }

    static func provideMemberManagementViewModel(groupKey: String?) -> MemberManagementViewModel {
        MemberManagementViewModel(groupKey: groupKey, userRepository: UserRepository())
    }

    static func provideMockTimetableViewModel() -> MockTimetableViewModel {
        MockTimetableViewModel(repository: TimetableRepository())
    }

    static func provideNotificationViewModel() -> NotificationViewModel {
        NotificationViewModel(notificationRepository: NotificationRepository())
    }

    static func provideProfileViewModel() -> ProfileViewModel {
        ProfileViewModel(profileRepository: ProfileRepository())
    }

    static func provideRequestViewModel() -> RequestViewModel {
        RequestViewModel(repository: GroupRepository())
    }

    static func provideSeatViewModel() -> SeatViewModel {
        SeatViewModel(repository: SeatRepository())
    }

    static func provideSemesterTimetableViewModel() -> SemesterTimetableViewModel {
        SemesterTimetableViewModel(repository: TimetableRepository())
    }

    static func provideSplashViewModel() -> SplashViewModel {
        SplashViewModel(authRepository: AuthRepository())
    }

    static func provideTab1ViewModel(groupId: String, groupKey: String?) -> Tab1ViewModel {
        Tab1ViewModel(
            groupId: groupId,
            groupKey: groupKey,
            articleRepository: ArticleRepository(groupKey: groupKey),
            groupRepository: GroupRepository()
        )
    }

    static func provideTab2ViewModel(groupKey: String?, isAdmin: Bool) -> Tab2ViewModel {
        Tab2ViewModel(groupKey: groupKey, isAdmin: isAdmin, repository: ScheduleRepository())
    }

    static func provideTab3ViewModel(groupKey: String?) -> Tab3ViewModel {
        Tab3ViewModel(groupKey: groupKey, userRepository: UserRepository())
    }

    static func provideTab4ViewModel(groupItem: GroupItem) -> Tab4ViewModel {
        Tab4ViewModel(groupItem: groupItem, groupRepository: GroupRepository())
    }

    static func provideUnivNoticeViewModel() -> UnivNoticeViewModel {
        UnivNoticeViewModel(repository: UnivNoticeRepository())
    }

    static func provideUpdateReplyViewModel(
        reply: ReplyItem,
        articleKey: String?,
        onUpdated: @escaping (ReplyItem) -> Void
    ) -> UpdateReplyViewModel {
        UpdateReplyViewModel(
            reply: reply,
            onUpdated: onUpdated,
            replyRepository: ReplyRepository(articleKey: articleKey)
        )
    }

    static func provideUserViewModel(member: MemberItem, groupKey: String?) -> UserViewModel {
        UserViewModel(member: member, groupKey: groupKey, userRepository: UserRepository())
    }

    static func provideYoutubeSearchViewModel() -> YoutubeSearchViewModel {
        YoutubeSearchViewModel(repository: YouTubeRepository())
    }
}
