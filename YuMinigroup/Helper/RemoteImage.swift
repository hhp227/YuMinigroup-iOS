//
//  RemoteImage.swift
//  YuMinigroup
//
//  KNU-iOS Helper/ImageLoader.swift의 NSCache 로딩 로직을 SwiftUI 뷰로 재구성.
//  LMS가 내려주는 이미지는 세션 쿠키 없이는 404/리다이렉트되므로, CookieStore.shared.cookieHeader를
//  "Cookie" 요청 헤더로 직접 부착해 URLSession으로 로딩한다 (iOS 15 대응을 위해 AsyncImage는 쓰지 않는다).
//

import SwiftUI

struct RemoteImage: View {
    private let urlString: String?
    private let placeholder: Image
    private let onLoaded: ((UIImage) -> Void)?

    @State private var uiImage: UIImage?

    private static let cache = NSCache<NSString, UIImage>()
    private static let didReplaceImage = Notification.Name("RemoteImage.didReplaceImage")

    // 주소는 그대로인데 내용만 바뀐 이미지(프로필 사진)를 캐시와 이미 떠 있는 화면에 바로 반영한다.
    static func replace(_ image: UIImage, for urlString: String) {
        cache.setObject(image, forKey: urlString as NSString)
        NotificationCenter.default.post(name: didReplaceImage, object: nil, userInfo: ["url": urlString, "image": image])
    }

    // placeholder는 로딩중·로딩 실패 시 보인다. 프로필 사진은 호출부에서 사람 아이콘을 따로 넘긴다.
    // onLoaded는 이미지를 얻으면(캐시 포함) 메인 스레드에서 불린다.
    init(urlString: String?, placeholder: Image = Image("image_placeholder"), onLoaded: ((UIImage) -> Void)? = nil) {
        self.urlString = urlString
        self.placeholder = placeholder
        self.onLoaded = onLoaded
    }

    var body: some View {
        Group {
            if let uiImage = uiImage {
                Image(uiImage: uiImage)
                    .resizable()
            } else {
                placeholder
                    .resizable()
            }
        }
        .onAppear(perform: load)
        .onChange(of: urlString) { _ in
            // 뷰 정체성은 그대로인 채 urlString만 바뀌는 경우(리스트 셀 재사용 등) .onAppear가 다시
            // 불리지 않으므로, 값이 바뀔 때 캐시된 이미지를 비우고 새로 로드한다(리뷰 IMPORTANT 5).
            uiImage = nil
            load()
        }
        .onReceive(NotificationCenter.default.publisher(for: RemoteImage.didReplaceImage)) { notification in
            if let url = notification.userInfo?["url"] as? String, url == urlString {
                uiImage = notification.userInfo?["image"] as? UIImage
            }
        }
    }

    private func load() {
        guard uiImage == nil, let urlString = urlString, let url = URL(string: urlString) else {
            return
        }
        if let cached = RemoteImage.cache.object(forKey: urlString as NSString) {
            uiImage = cached
            onLoaded?(cached)
            return
        }
        var request = URLRequest(url: url)

        // 학교 세션 쿠키는 학교 서버에만 보낸다 — Firebase Storage 등 외부 이미지에는 붙이지 않는다.
        if url.host?.hasSuffix("yu.ac.kr") == true, let cookieHeader = CookieStore.shared.cookieHeader {
            request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }
        URLSession.shared.dataTask(with: request) { data, _, error in
            guard error == nil, let data = data, let image = UIImage(data: data) else {
                return
            }
            RemoteImage.cache.setObject(image, forKey: urlString as NSString)
            DispatchQueue.main.async {
                self.uiImage = image
                self.onLoaded?(image)
            }
        }.resume()
    }
}
