//
//  CompanionScreenView.swift
//  Delta
//
//  Full-screen UI shown on the iPhone acting as the DS bottom screen.
//

import SwiftUI
import AVFoundation

struct CompanionScreenView: View
{
    @Environment(\.dismiss)
    private var dismiss

    @StateObject
    private var client = CompanionScreenClient()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch client.state
            {
            case .connected:
                CompanionScreenTouchSurface(client: client)
                    .ignoresSafeArea()
                    .overlay(alignment: .topLeading) { closeButton.opacity(0.35) }

            case .browsing:
                hostList

            case .connecting(let host):
                VStack(spacing: 16) {
                    ProgressView().tint(.white)
                    Text("Connecting to \(host.deviceName)…").foregroundColor(.white)
                }
                .overlay(alignment: .topLeading) { closeButton }

            case .failed(let message):
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                    Text(message).multilineTextAlignment(.center)
                    Button("Try Again") { client.startBrowsing() }
                        .buttonStyle(.borderedProminent)
                }
                .foregroundColor(.white)
                .padding()
            }
        }
        .statusBarHidden(isConnected)
        .persistentSystemOverlays(isConnected ? .hidden : .automatic)
        .onAppear {
            client.startBrowsing()
        }
        .onDisappear {
            client.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: isConnected) { _, isConnected in
            // Keep the screen awake while acting as a game screen.
            UIApplication.shared.isIdleTimerDisabled = isConnected
        }
    }

    private var isConnected: Bool {
        if case .connected = client.state { return true }
        return false
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.title)
                .foregroundStyle(.white)
                .padding()
        }
    }

    private var hostList: some View {
        NavigationStack {
            List {
                Section {
                    if client.hosts.isEmpty
                    {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for nearby iPhones…").foregroundColor(.secondary)
                        }
                    }
                    else
                    {
                        ForEach(client.hosts) { host in
                            Button {
                                client.connect(to: host)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(host.deviceName).foregroundColor(.primary)
                                    if let gameName = host.gameName
                                    {
                                        Text(gameName).font(.caption).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                } footer: {
                    Text("On the other iPhone, turn on Settings → Video → Share Bottom Screen, then start a DS game. Both iPhones need Wi-Fi and Bluetooth turned on, but don’t need to be on the same network.")
                }
            }
            .navigationTitle("DS Bottom Screen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// UIKit-backed surface: SwiftUI gestures add latency and don't report raw touch-down,
/// so touches are tracked manually (same approach as DeltaCore's TouchInputView).
private struct CompanionScreenTouchSurface: UIViewRepresentable
{
    let client: CompanionScreenClient

    func makeUIView(context: Context) -> CompanionScreenTouchView
    {
        let view = CompanionScreenTouchView()
        view.touchHandler = { [weak client] point in client?.sendTouch(point) }
        client.frameHandler = { [weak view] image in view?.image = image }
        return view
    }

    func updateUIView(_ uiView: CompanionScreenTouchView, context: Context) {}

    static func dismantleUIView(_ uiView: CompanionScreenTouchView, coordinator: ())
    {
        uiView.touchHandler?(nil)
    }
}

final class CompanionScreenTouchView: UIView
{
    /// Native DS screen size; used for aspect-fitting.
    private static let screenSize = CGSize(width: 256, height: 192)

    var touchHandler: ((CGPoint?) -> Void)?

    var image: UIImage? {
        get { self.imageView.image }
        set { self.imageView.image = newValue }
    }

    private let imageView = UIImageView()

    override init(frame: CGRect)
    {
        super.init(frame: frame)

        self.backgroundColor = .black
        self.isMultipleTouchEnabled = false

        self.imageView.contentMode = .scaleToFill // We size it to exact aspect-fit rect ourselves.
        self.imageView.layer.magnificationFilter = .nearest // Crisp pixels, like Delta's default.
        self.addSubview(self.imageView)
    }

    required init?(coder: NSCoder)
    {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews()
    {
        super.layoutSubviews()
        self.imageView.frame = AVMakeRect(aspectRatio: Self.screenSize, insideRect: self.bounds).integral
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?)
    {
        self.touchesMoved(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?)
    {
        guard let touch = touches.first else { return }

        let location = touch.location(in: self.imageView)
        let size = self.imageView.bounds.size
        guard size.width > 0, size.height > 0 else { return }

        let point = CGPoint(x: min(max(location.x / size.width, 0), 1),
                            y: min(max(location.y / size.height, 0), 1))
        self.touchHandler?(point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?)
    {
        self.touchHandler?(nil)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?)
    {
        self.touchHandler?(nil)
    }
}
