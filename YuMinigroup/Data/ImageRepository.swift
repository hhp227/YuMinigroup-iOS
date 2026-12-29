//
//  ImageRepository.swift
//  YuMinigroup
//
//  Android data/ImageRepository 대응
//

import Photos
import UIKit

final class ImageRepository {
    private let imageLocalDataSource = ImageLocalDataSource()

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        imageLocalDataSource.requestAuthorization(completion: completion)
    }

    func fetchImages(onChange: @escaping (PHFetchResult<PHAsset>) -> Void) {
        imageLocalDataSource.fetchImages(onChange: onChange)
    }

    func requestThumbnail(_ asset: PHAsset, completion: @escaping (UIImage) -> Void) {
        imageLocalDataSource.requestThumbnail(asset, completion: completion)
    }

    func compressImage(_ asset: PHAsset, completion: @escaping (Result<Data, Error>) -> Void) {
        imageLocalDataSource.compressImage(asset, completion: completion)
    }
}
