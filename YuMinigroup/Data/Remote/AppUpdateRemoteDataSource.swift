//
//  AppUpdateRemoteDataSource.swift
//  YuMinigroup
//
//  Android의 data.remote.AppUpdateRemoteDataSource(Play In-App Updates) 대응 — App Store 조회 API로 새 버전을 확인한다
//

import UIKit

final class AppUpdateRemoteDataSource {
    private static let lookupURL = "https://itunes.apple.com/lookup"

    private static let country = "kr"

    /// App Store에 이 기기에서 받을 수 있는 새 버전이 있으면 그 정보를, 없으면 nil을 넘긴다. 아직 출시하지 않은 앱도 nil이다.
    func getAvailableUpdate(completion: @escaping (Resource<AppUpdate?>) -> Void) {
        guard let bundleId = Bundle.main.bundleIdentifier,
              let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            completion(.success(nil))
            return
        }
        let urlString = "\(Self.lookupURL)?bundleId=\(bundleId)&country=\(Self.country)"

        completion(.loading)
        HttpClient.request(urlString) { result in
            switch result {
            case .success(let response):
                guard let json = (try? JSONSerialization.jsonObject(with: Data(response.utf8))) as? [String: Any],
                      let results = json["results"] as? [[String: Any]] else {
                    completion(.error("스토어의 버전을 확인하지 못했습니다."))
                    return
                }
                completion(.success(results.first.flatMap { Self.parseUpdate($0, currentVersion: currentVersion) }))
            case .failure(let error):
                completion(.error(error.localizedDescription))
            }
        }
    }

    private static func parseUpdate(_ item: [String: Any], currentVersion: String) -> AppUpdate? {
        guard let version = item["version"] as? String,
              let storeURL = (item["trackViewUrl"] as? String).flatMap({ URL(string: $0) }),
              isVersion(version, newerThan: currentVersion) else {
            return nil
        }
        // 이 기기의 iOS가 새 버전을 지원하지 않으면 업데이트할 수 없으므로 알리지 않는다
        if let minimumOsVersion = item["minimumOsVersion"] as? String, isVersion(minimumOsVersion, newerThan: UIDevice.current.systemVersion) {
            return nil
        }
        return AppUpdate(version: version, storeURL: storeURL)
    }

    /// 1.10은 1.9보다 높고 1.0과 1.0.0은 같다
    private static func isVersion(_ version: String, newerThan other: String) -> Bool {
        let lhs = version.split(separator: ".").map { Int($0) ?? 0 }
        let rhs = other.split(separator: ".").map { Int($0) ?? 0 }

        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0

            if left != right {
                return left > right
            }
        }
        return false
    }
}
