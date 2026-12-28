//
//  NativeAdRemoteDataSource.swift
//  YuMinigroup
//
//  Android data.remote.NativeAdRemoteDataSource 대응
//

import Foundation
import GoogleMobileAds

final class NativeAdRemoteDataSource: NSObject {
    // 구글이 제공하는 테스트 광고 단위. 출시 전에 AdMob에서 만든 iOS 광고 단위 ID로 바꿔야 수익이 난다
    // (Info.plist의 GADApplicationIdentifier도 함께 바꾼다)
    private static let adUnitID = "ca-app-pub-3940256099942544/3986624511"

    // 광고가 도착할 때까지 붙잡아 둔다 — AdLoader의 delegate는 약한 참조다
    private var adLoader: AdLoader?

    private var completion: ((Resource<NativeAd>) -> Void)?

    func fetchNativeAd(completion: @escaping (Resource<NativeAd>) -> Void) {
        let adLoader = AdLoader(adUnitID: NativeAdRemoteDataSource.adUnitID, rootViewController: nil, adTypes: [.native], options: nil)

        self.completion = completion
        self.adLoader = adLoader
        adLoader.delegate = self
        completion(.loading)
        adLoader.load(Request())
    }

    private func finish(_ result: Resource<NativeAd>) {
        let completion = self.completion

        self.completion = nil
        adLoader = nil
        completion?(result)
    }
}

extension NativeAdRemoteDataSource: NativeAdLoaderDelegate {
    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        finish(.success(nativeAd))
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        finish(.error(error.localizedDescription))
    }
}
