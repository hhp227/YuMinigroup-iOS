//
//  AppUpdateRepository.swift
//  YuMinigroup
//
//  Android의 data.AppUpdateRepository 대응
//

import Foundation

final class AppUpdateRepository {
    private static let postponeInterval: TimeInterval = 24 * 60 * 60

    private let remote = AppUpdateRemoteDataSource()

    private let local = AppUpdateLocalDataSource()

    /// 알려야 할 새 버전을 넘긴다. 새 버전이 없거나 미룬 지 하루가 지나지 않았으면 nil이다.
    func getAvailableUpdate(completion: @escaping (Resource<AppUpdate?>) -> Void) {
        remote.getAvailableUpdate { [weak self] result in
            if case .success(let update?) = result, self?.isPostponed(update) == true {
                completion(.success(nil))
            } else {
                completion(result)
            }
        }
    }

    func postpone(_ update: AppUpdate) {
        local.setPostponed(version: update.version, date: Date())
    }

    private func isPostponed(_ update: AppUpdate) -> Bool {
        guard local.postponedVersion == update.version, let postponedDate = local.postponedDate else {
            return false
        }
        let elapsed = Date().timeIntervalSince(postponedDate)

        // 기기 시계를 되돌리면 경과 시간이 음수가 되므로 그때는 다시 알린다
        return elapsed >= 0 && elapsed < Self.postponeInterval
    }
}
