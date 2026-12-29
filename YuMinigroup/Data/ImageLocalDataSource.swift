//
//  ImageLocalDataSource.swift
//  YuMinigroup
//
//  Android data/local/ImageLocalDataSource 대응 — 기기의 사진 목록을 읽고, 보낼 사진을 압축한다
//

import ImageIO
import Photos
import UIKit

final class ImageLocalDataSource: NSObject, PHPhotoLibraryChangeObserver {
    private static let maxLength: CGFloat = 2048

    private static let maxBytes = 1024 * 1024

    private static let minQuality: CGFloat = 0.3

    private var fetchResult: PHFetchResult<PHAsset>?

    private var onChange: ((PHFetchResult<PHAsset>) -> Void)?

    deinit {
        if onChange != nil {
            PHPhotoLibrary.shared().unregisterChangeObserver(self)
        }
    }

    // 일부 사진만 허용한 경우도 사용할 수 있다
    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                completion(status == .authorized || status == .limited)
            }
        }
    }

    // 최근에 찍은 순서로 읽는다. PHFetchResult는 필요한 만큼만 불러오므로 페이지를 나누지 않는다.
    // 허용한 사진이 바뀌면 onChange로 새 목록을 다시 넘긴다
    func fetchImages(onChange: @escaping (PHFetchResult<PHAsset>) -> Void) {
        let options = PHFetchOptions()

        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: .image, options: options)

        if self.onChange == nil {
            PHPhotoLibrary.shared().register(self)
        }
        self.onChange = onChange
        fetchResult = result
        onChange(result)
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        DispatchQueue.main.async { [weak self] in
            if let self = self, let fetchResult = self.fetchResult, let details = changeInstance.changeDetails(for: fetchResult) {
                self.fetchResult = details.fetchResultAfterChanges
                self.onChange?(details.fetchResultAfterChanges)
            }
        }
    }

    // 업로드를 기다리는 동안 보여줄 미리보기. 흐린 이미지가 먼저 오고 선명한 이미지가 이어서 올 수 있다
    func requestThumbnail(_ asset: PHAsset, completion: @escaping (UIImage) -> Void) {
        let options = PHImageRequestOptions()

        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 660, height: 660), contentMode: .aspectFill, options: options) { image, _ in
            if let image = image {
                completion(image)
            }
        }
    }

    // 사진을 회전 정보까지 반영해 1MB 이하의 JPEG로 만든다
    func compressImage(_ asset: PHAsset, completion: @escaping (Result<Data, Error>) -> Void) {
        let options = PHImageRequestOptions()

        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
            DispatchQueue.global(qos: .userInitiated).async {
                let compressedData = data.flatMap(ImageLocalDataSource.compress)

                DispatchQueue.main.async {
                    if let compressedData = compressedData {
                        completion(.success(compressedData))
                    } else {
                        completion(.failure(info?[PHImageErrorKey] as? Error ?? AppError(message: "이미지를 읽을 수 없습니다.")))
                    }
                }
            }
        }
    }

    // 품질을 먼저 낮추고, 그래도 크면 크기를 줄인다
    private static func compress(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxLength
        ]

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        var image = resized(UIImage(cgImage: cgImage), scale: 1)
        var quality: CGFloat = 0.9
        var result = image.jpegData(compressionQuality: quality)

        while let current = result, current.count > maxBytes {
            if quality > minQuality {
                quality -= 0.05
            } else {
                image = resized(image, scale: 0.85)
            }
            result = image.jpegData(compressionQuality: quality)
        }
        return result
    }

    // JPEG에는 투명도가 없으므로 흰 바탕에 그린다
    private static func resized(_ image: UIImage, scale: CGFloat) -> UIImage {
        let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()

        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
