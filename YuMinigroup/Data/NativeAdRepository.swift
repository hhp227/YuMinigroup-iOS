//
//  NativeAdRepository.swift
//  YuMinigroup
//
//  NativeAdRemoteDataSource를 그대로 위임하는 순수 패스스루.
//

import Foundation
import GoogleMobileAds

final class NativeAdRepository {
    private let remote = NativeAdRemoteDataSource()

    func fetchNativeAd(completion: @escaping (Resource<NativeAd>) -> Void) {
        remote.fetchNativeAd(completion: completion)
    }
}
