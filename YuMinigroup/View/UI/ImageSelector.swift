//
//  ImageSelector.swift
//  YuMinigroup
//
//  채팅 입력창 아래, 키보드 자리에 펼치는 사진 선택 칸 (Android activity_chat의 rv_local_image 대응)
//

import Photos
import SwiftUI

struct ImageSelector: View {
    let images: PHFetchResult<PHAsset>?
    let selectedImage: PHAsset?
    let onSelect: (PHAsset) -> Void

    private static let spacing: CGFloat = 4

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: ImageSelector.spacing), count: 3), spacing: ImageSelector.spacing) {
                ForEach(0..<(images?.count ?? 0), id: \.self) { index in
                    // 허용한 사진이 줄어드는 순간에는 예전 순번으로 불릴 수 있다
                    if let images = images, index < images.count {
                        let asset = images.object(at: index)

                        LocalImageItem(asset: asset, isSelected: asset == selectedImage)
                            .id(asset.localIdentifier)
                            .onTapGesture {
                                onSelect(asset)
                            }
                    }
                }
            }
            .padding(ImageSelector.spacing)
        }
        .background(Color(uiColor: .secondarySystemBackground).ignoresSafeArea(edges: .bottom))
    }
}

private struct LocalImageItem: View {
    let asset: PHAsset
    let isSelected: Bool

    @State private var thumbnail: UIImage?
    @State private var requestId: PHImageRequestID?

    var body: some View {
        Color.gray.opacity(0.25)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let thumbnail = thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                        .background(Circle().fill(Color.white))
                        .padding(6)
                }
            }
            .onAppear(perform: load)
            .onDisappear {
                if let requestId = requestId {
                    PHImageManager.default().cancelImageRequest(requestId)
                }
                requestId = nil
            }
    }

    private func load() {
        let options = PHImageRequestOptions()

        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        requestId = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 360, height: 360), contentMode: .aspectFill, options: options) { image, _ in
            if let image = image {
                thumbnail = image
            }
        }
    }
}
