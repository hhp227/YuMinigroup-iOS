//
//  NativeAdCell.swift
//  YuMinigroup
//
//  Android group_grid_ad.xml 대응 — 가입한 그룹이 홀수일 때 마지막 칸을 채우는 네이티브 광고.
//  클릭과 노출은 NativeAdView(UIKit)에 연결된 뷰에서만 집계되므로 UIViewRepresentable로 감싼다.
//

import SwiftUI
import GoogleMobileAds

struct NativeAdCell: View {
    let nativeAd: NativeAd?

    var body: some View {
        NativeAdRepresentable(nativeAd: nativeAd)
            .groupCardStyle()
    }
}

extension View {
    // 메인화면 그리드의 카드 모양 — 그룹 카드와 광고가 같은 줄에 놓이므로 함께 쓴다.
    // Android group_grid_item.xml의 이미지 100 + 글자 영역 65 = 165
    func groupCardStyle() -> some View {
        frame(height: 165, alignment: .top)
            .background(Color(uiColor: .systemBackground))
            .cornerRadius(4)
            .shadow(color: .black.opacity(0.24), radius: 2, y: 1.5)
    }
}

private struct NativeAdRepresentable: UIViewRepresentable {
    let nativeAd: NativeAd?

    func makeUIView(context: Context) -> GroupNativeAdView {
        GroupNativeAdView()
    }

    func updateUIView(_ uiView: GroupNativeAdView, context: Context) {
        uiView.bind(nativeAd)
    }
}

private final class GroupNativeAdView: NativeAdView {
    private let adMediaView = MediaView()

    private let placeholderView = AdPlaceholderView()

    private let attributionLabel = UILabel()

    private let headlineLabel = UILabel()

    private let advertiserLabel = UILabel()

    private let bodyLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    private func setupViews() {
        let textStackView = UIStackView(arrangedSubviews: [headlineLabel, advertiserLabel, bodyLabel])

        clipsToBounds = true
        adMediaView.translatesAutoresizingMaskIntoConstraints = false
        adMediaView.contentMode = .scaleAspectFill
        adMediaView.clipsToBounds = true
        adMediaView.backgroundColor = UIColor(white: 238 / 255, alpha: 1)
        attributionLabel.translatesAutoresizingMaskIntoConstraints = false
        attributionLabel.text = "광고"
        attributionLabel.font = .systemFont(ofSize: 12)
        attributionLabel.textColor = .white
        attributionLabel.backgroundColor = UIColor(red: 1, green: 204 / 255, blue: 102 / 255, alpha: 1)
        headlineLabel.font = .boldSystemFont(ofSize: 11)
        headlineLabel.textColor = .link
        headlineLabel.numberOfLines = 2
        advertiserLabel.font = .boldSystemFont(ofSize: 9)
        advertiserLabel.textColor = .secondaryLabel
        bodyLabel.font = .systemFont(ofSize: 8)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 3
        textStackView.translatesAutoresizingMaskIntoConstraints = false
        textStackView.axis = .vertical
        textStackView.spacing = 1
        placeholderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(adMediaView)
        addSubview(textStackView)
        addSubview(placeholderView)
        addSubview(attributionLabel)
        NSLayoutConstraint.activate([
            adMediaView.topAnchor.constraint(equalTo: topAnchor),
            adMediaView.leadingAnchor.constraint(equalTo: leadingAnchor),
            adMediaView.trailingAnchor.constraint(equalTo: trailingAnchor),
            adMediaView.heightAnchor.constraint(equalToConstant: 100),
            attributionLabel.topAnchor.constraint(equalTo: topAnchor),
            attributionLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            textStackView.topAnchor.constraint(equalTo: adMediaView.bottomAnchor, constant: 3),
            textStackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            textStackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            textStackView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            placeholderView.topAnchor.constraint(equalTo: topAnchor),
            placeholderView.leadingAnchor.constraint(equalTo: leadingAnchor),
            placeholderView.trailingAnchor.constraint(equalTo: trailingAnchor),
            placeholderView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        mediaView = adMediaView
        headlineView = headlineLabel
        advertiserView = advertiserLabel
        bodyView = bodyLabel
    }

    // 광고를 눌렀을 때 광고 페이지를 띄울 화면
    override func didMoveToWindow() {
        super.didMoveToWindow()
        nativeAd?.rootViewController = window?.rootViewController
    }

    // 광고가 없으면(불러오는 중이거나 실패) 줄이 채워지도록 안내 문구가 있는 칸을 보여준다
    func bind(_ nativeAd: NativeAd?) {
        guard let nativeAd = nativeAd, nativeAd !== self.nativeAd else {
            return
        }
        placeholderView.isHidden = true
        headlineLabel.text = nativeAd.headline
        adMediaView.mediaContent = nativeAd.mediaContent
        bodyLabel.text = nativeAd.body
        advertiserLabel.text = nativeAd.advertiser
        advertiserLabel.isHidden = nativeAd.advertiser == nil
        nativeAd.rootViewController = window?.rootViewController
        // 마지막에 넣어야 위에서 채운 뷰에 클릭과 노출이 연결된다
        self.nativeAd = nativeAd
    }
}

// 광고를 받기 전까지 빈 칸 대신 보여주는 안내. 누를 수 없고 광고가 오면 사라진다
private final class AdPlaceholderView: UIView {
    private let bannerView = AdPlaceholderBannerView()

    private let iconView = UIImageView(image: UIImage(systemName: "megaphone.fill"))

    private let iconBackgroundView = UIView()

    private let titleLabel = UILabel()

    private let bodyLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    private func setupViews() {
        backgroundColor = .systemBackground
        isUserInteractionEnabled = false
        iconBackgroundView.backgroundColor = UIColor(white: 1, alpha: 0.2)
        iconBackgroundView.layer.cornerRadius = 28
        iconView.tintColor = .white
        iconView.contentMode = .scaleAspectFit
        titleLabel.text = "광고 준비 중"
        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = .label
        bodyLabel.text = "새로운 소식을 가져오고 있어요"
        bodyLabel.font = .systemFont(ofSize: 12)
        bodyLabel.textColor = .secondaryLabel
        [bannerView, iconBackgroundView, iconView, titleLabel, bodyLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        NSLayoutConstraint.activate([
            bannerView.topAnchor.constraint(equalTo: topAnchor),
            bannerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            bannerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bannerView.heightAnchor.constraint(equalToConstant: 100),
            iconBackgroundView.centerXAnchor.constraint(equalTo: bannerView.centerXAnchor),
            iconBackgroundView.centerYAnchor.constraint(equalTo: bannerView.centerYAnchor),
            iconBackgroundView.widthAnchor.constraint(equalToConstant: 56),
            iconBackgroundView.heightAnchor.constraint(equalToConstant: 56),
            iconView.centerXAnchor.constraint(equalTo: bannerView.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: bannerView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 32),
            iconView.heightAnchor.constraint(equalToConstant: 32),
            titleLabel.topAnchor.constraint(equalTo: bannerView.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            bodyLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            bodyLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor)
        ])
    }
}

private final class AdPlaceholderBannerView: UIView {
    override class var layerClass: AnyClass {
        CAGradientLayer.self
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupGradient()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupGradient()
    }

    private func setupGradient() {
        guard let gradientLayer = layer as? CAGradientLayer else {
            return
        }
        gradientLayer.colors = [UIColor(red: 53 / 255, green: 73 / 255, blue: 182 / 255, alpha: 1).cgColor, UIColor(red: 79 / 255, green: 195 / 255, blue: 247 / 255, alpha: 1).cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
    }
}
