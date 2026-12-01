//
//  CompanionScreenHost.swift
//  Delta
//
//  Runs on the iPhone playing the game. Advertises itself to nearby Delta
//  installs, streams the DS bottom screen to one companion iPhone, and
//  forwards that companion's touches back to the emulator.
//

import UIKit
import MultipeerConnectivity

final class CompanionScreenHost: NSObject
{
    /// Returns the current bottom-screen image. Called on a background queue.
    var frameProvider: (() -> CGImage?)?

    /// Called on the main queue with a normalized point, or nil when the finger lifts.
    var touchHandler: ((CGPoint?) -> Void)?

    /// Called on the main queue whenever a companion connects or disconnects.
    var connectionHandler: ((Bool) -> Void)?

    private(set) var isConnected = false {
        didSet {
            guard isConnected != oldValue else { return }
            let isConnected = self.isConnected
            DispatchQueue.main.async { self.connectionHandler?(isConnected) }
        }
    }

    private let gameName: String

    private let peerID = MCPeerID(displayName: UIDevice.current.name)
    private lazy var session: MCSession = {
        let session = MCSession(peer: self.peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        return session
    }()

    private var advertiser: MCNearbyServiceAdvertiser?

    private let streamQueue = DispatchQueue(label: "com.rileytestut.Delta.CompanionScreenHost", qos: .userInteractive)
    private var streamTimer: DispatchSourceTimer?
    private var lastSentFrame: Data?

    init(gameName: String)
    {
        self.gameName = gameName
        super.init()
    }

    deinit
    {
        // Can't capture self asynchronously here, so tear down synchronously.
        // Callers are expected to call stop() first; this is a safety net.
        self.advertiser?.stopAdvertisingPeer()
        self.streamTimer?.cancel()
        self.session.disconnect()
    }

    func start()
    {
        guard self.advertiser == nil else { return }

        let advertiser = MCNearbyServiceAdvertiser(peer: self.peerID, discoveryInfo: ["game": String(self.gameName.prefix(100))], serviceType: CompanionScreen.serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
    }

    func stop()
    {
        self.advertiser?.stopAdvertisingPeer()
        self.advertiser = nil

        self.stopStreaming()

        if !self.session.connectedPeers.isEmpty
        {
            try? self.session.send(CompanionScreenMessage.goodbye.data, toPeers: self.session.connectedPeers, with: .reliable)
        }

        self.session.disconnect()
        self.isConnected = false

        // Never leave a finger "stuck" down in the emulator.
        DispatchQueue.main.async { self.touchHandler?(nil) }
    }
}

private extension CompanionScreenHost
{
    func startStreaming()
    {
        self.streamQueue.async {
            guard self.streamTimer == nil else { return }

            self.lastSentFrame = nil

            let timer = DispatchSource.makeTimerSource(queue: self.streamQueue)
            let interval = 1.0 / CompanionScreen.framesPerSecond
            timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(2))
            timer.setEventHandler { [weak self] in self?.sendFrame() }
            timer.resume()

            self.streamTimer = timer
        }
    }

    func stopStreaming()
    {
        self.streamQueue.async {
            self.streamTimer?.cancel()
            self.streamTimer = nil
            self.lastSentFrame = nil
        }
    }

    // Runs on streamQueue.
    func sendFrame()
    {
        let peers = self.session.connectedPeers
        guard !peers.isEmpty, let image = self.frameProvider?() else { return }

        guard let jpeg = autoreleasepool(invoking: { UIImage(cgImage: image).jpegData(compressionQuality: CompanionScreen.jpegQuality) }) else { return }

        // Skip identical frames (paused game, static menus) to save bandwidth and battery.
        guard jpeg != self.lastSentFrame else { return }
        self.lastSentFrame = jpeg

        // Unreliable: a dropped frame is better than a late one.
        try? self.session.send(CompanionScreenMessage.frame(jpeg).data, toPeers: peers, with: .unreliable)
    }
}

extension CompanionScreenHost: MCNearbyServiceAdvertiserDelegate
{
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void)
    {
        // One companion at a time; the companion must speak our protocol version.
        let isCompatible = context?.first == CompanionScreen.protocolVersion
        let accept = isCompatible && self.session.connectedPeers.isEmpty
        invitationHandler(accept, accept ? self.session : nil)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error)
    {
        print("[CompanionScreen] Failed to advertise:", error)
    }
}

extension CompanionScreenHost: MCSessionDelegate
{
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState)
    {
        switch state
        {
        case .connected:
            self.isConnected = true

            let hello = CompanionScreenMessage.hello(version: CompanionScreen.protocolVersion, gameName: self.gameName)
            try? session.send(hello.data, toPeers: [peerID], with: .reliable)

            self.startStreaming()

        case .notConnected:
            if session.connectedPeers.isEmpty
            {
                self.isConnected = false
                self.stopStreaming()
                DispatchQueue.main.async { self.touchHandler?(nil) }
            }

        case .connecting: break
        @unknown default: break
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID)
    {
        guard let message = CompanionScreenMessage(data: data) else { return }

        switch message
        {
        case .touch(let point): DispatchQueue.main.async { self.touchHandler?(point) }
        case .touchEnded: DispatchQueue.main.async { self.touchHandler?(nil) }
        case .hello, .frame, .goodbye: break // Host-originated; ignore.
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
