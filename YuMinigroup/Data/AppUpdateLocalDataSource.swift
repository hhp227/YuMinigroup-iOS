//
//  AppUpdateLocalDataSource.swift
//  YuMinigroup
//
//  Android의 data.local.AppUpdateLocalDataSource 대응 — 업데이트를 미룬 버전과 시각
//

import Foundation

final class AppUpdateLocalDataSource {
    private static let KEY_POSTPONED_VERSION = "update_postponed_version"

    private static let KEY_POSTPONED_DATE = "update_postponed_date"

    private let defaults = UserDefaults.standard

    var postponedVersion: String? {
        return defaults.string(forKey: Self.KEY_POSTPONED_VERSION)
    }

    var postponedDate: Date? {
        return defaults.object(forKey: Self.KEY_POSTPONED_DATE) as? Date
    }

    func setPostponed(version: String, date: Date) {
        defaults.set(version, forKey: Self.KEY_POSTPONED_VERSION)
        defaults.set(date, forKey: Self.KEY_POSTPONED_DATE)
    }
}
