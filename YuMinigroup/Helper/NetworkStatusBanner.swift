//
//  NetworkStatusBanner.swift
//  YuMinigroup
//
//  Android helper.NetworkStatusBanner 대응 — 인터넷이 끊기면 화면 상단에 알림을 띄우고, 다시 연결되면
//  잠깐 알린 뒤 숨긴다. 별도 UIWindow에 그려 모달 위에도 보이며, 터치는 가로채지 않는다.
//

import UIKit
import Network

final class NetworkStatusBanner {
    static let shared = NetworkStatusBanner()

    // Wi-Fi ↔ 셀룰러 전환처럼 순간적인 끊김은 알리지 않는다
    private static let offlineConfirmDelay: TimeInterval = 1

    private static let recoveredDisplayDuration: TimeInterval = 1.8

    private static let fadeDuration: TimeInterval = 0.2

    private enum State {
        case hidden
        case offline
        case recovered
    }

    private let monitor = NWPathMonitor()

    private let bannerViewController = NetworkStatusBannerViewController()

    private var window: UIWindow?

    private var state = State.hidden

    private var isStarted = false

    private var isOnline = true

    private var pendingWork: DispatchWorkItem?

    private init() {
    }

    // 앱 시작 시 메인 스레드에서 한 번 호출한다
    func start() {
        guard !isStarted else {
            return
        }
        isStarted = true
        // 화면(scene)이 준비되기 전에 끊김이 확정됐다면 활성화될 때 표시한다
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.render()
        }
        monitor.pathUpdateHandler = { [weak self] path in
            self?.networkDidChange(isOnline: path.status == .satisfied)
        }
        monitor.start(queue: .main)
    }

    private func networkDidChange(isOnline: Bool) {
        guard self.isOnline != isOnline else {
            return
        }
        self.isOnline = isOnline
        if isOnline {
            if state == .offline {
                setState(.recovered)
                schedule(after: NetworkStatusBanner.recoveredDisplayDuration, state: .hidden)
            } else if state == .hidden {
                pendingWork?.cancel()
            } else {
                schedule(after: NetworkStatusBanner.recoveredDisplayDuration, state: .hidden)
            }
        } else {
            schedule(after: NetworkStatusBanner.offlineConfirmDelay, state: .offline)
        }
    }

    private func schedule(after delay: TimeInterval, state: State) {
        pendingWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.setState(state)
        }

        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func setState(_ state: State) {
        self.state = state
        render()
        switch state {
        case .hidden:
            break
        case .offline, .recovered:
            UIAccessibility.post(notification: .announcement, argument: bannerViewController.label.text)
        }
    }

    private func render() {
        switch state {
        case .hidden:
            hide()
        case .offline:
            show(text: "인터넷 연결이 끊겼습니다", color: UIColor(white: 0.2, alpha: 0.94))
        case .recovered:
            show(text: "인터넷에 다시 연결되었습니다", color: UIColor(red: 0.18, green: 0.49, blue: 0.2, alpha: 0.94))
        }
    }

    private func show(text: String, color: UIColor) {
        bannerViewController.loadViewIfNeeded()
        bannerViewController.label.text = text
        bannerViewController.bannerView.backgroundColor = color
        if window == nil {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }

            guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) else {
                return
            }
            let window = UIWindow(windowScene: scene)

            window.windowLevel = .normal + 1
            window.backgroundColor = .clear
            window.isUserInteractionEnabled = false
            window.rootViewController = bannerViewController
            bannerViewController.bannerView.alpha = 0
            self.window = window
        }
        // 키 윈도우가 되면 키보드 입력을 빼앗으므로 makeKeyAndVisible을 쓰지 않는다
        window?.isHidden = false
        UIView.animate(withDuration: NetworkStatusBanner.fadeDuration, delay: 0, options: .beginFromCurrentState) {
            self.bannerViewController.bannerView.alpha = 1
        }
    }

    private func hide() {
        guard window != nil else {
            return
        }
        UIView.animate(withDuration: NetworkStatusBanner.fadeDuration, delay: 0, options: .beginFromCurrentState, animations: {
            self.bannerViewController.bannerView.alpha = 0
        }, completion: { _ in
            if self.state == .hidden {
                self.window?.isHidden = true
                self.window = nil
            }
        })
    }
}

private final class NetworkStatusBannerViewController: UIViewController {
    let bannerView = UIView()

    let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        bannerView.layer.cornerRadius = 17
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 13)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bannerView)
        bannerView.addSubview(label)
        NSLayoutConstraint.activate([
            bannerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 5),
            bannerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            bannerView.heightAnchor.constraint(equalToConstant: 34),
            label.leadingAnchor.constraint(equalTo: bannerView.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: bannerView.trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: bannerView.centerYAnchor)
        ])
    }
}
