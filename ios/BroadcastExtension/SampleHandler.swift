import ReplayKit

/// Broadcast Upload Extension entry — captures screen and streams via WebRTC.
class SampleHandler: RPBroadcastSampleHandler {

    private var signaling = SignalingClient()
    private var webRtcEngine: WebRtcBroadcastEngine?
    private var isStreaming = false
    private var startTask: Task<Void, Never>?
    private var stopObserver: DarwinObserver?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        ARLog.info("Broadcast", "broadcastStarted")
#if canImport(WebRTC)
        ReplayKitAudioDevice.shared.prepareForBroadcast()
#endif
        guard let snapshot = SessionStore.load() else {
            let container = SessionStore.appGroupContainerURL()?.path ?? "nil"
            ARLog.error("Broadcast", "no session in App Group (container=\(container)) — link receiver in app first")
            BroadcastNotification.postFailed()
            finishBroadcastWithError(NSError(
                domain: "AndroidRemote",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "No TV connected. Open AndroidTV Cast, connect to your TV, then start the broadcast from the app."]
            ))
            return
        }

        ARLog.info(
            "Broadcast",
            "session=\(ARLog.sessionPrefix(snapshot.sessionId)) relay=\(snapshot.signalingHost):\(snapshot.signalingPort) transport=\(snapshot.transport.rawValue)"
        )
        ARLog.configureRelay(
            host: snapshot.signalingHost,
            port: snapshot.signalingPort,
            sessionId: snapshot.sessionId
        )

        // Extension memory budget (~50 MB): use 720p profile, not full lanRelay 1080p.
        let streamConfig: StreamConfig = snapshot.transport == .directLanRelay
            ? .broadcastExtension
            : .castReceiver

        signaling = SignalingClient()
        signaling.bind(snapshot: snapshot)
        let engine = WebRtcBroadcastEngine(signaling: signaling, streamConfig: streamConfig)
        webRtcEngine = engine
        stopObserver = BroadcastNotification.observeStopRequested { [weak self] in
            DispatchQueue.main.async { self?.stopRequestedByApp() }
        }

        startTask = Task {
            do {
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { [weak self] in
                        guard let self, let engine = self.webRtcEngine else { return }
                        engine.onCaptureReady = { [weak self] in
                            ARLog.info("Broadcast", "video capture ready")
                            self?.isStreaming = true
                            BroadcastNotification.postStarted()
                        }
                        try await engine.start(session: snapshot)
                        // Cast mode: the engine has already reported "connected", which is what the
                        // app polls for. Posting "broadcasting" over it can hide it between two polls.
                        if snapshot.transport != .castReceiver {
                            try? await signaling.updateSessionStatus(sessionId: snapshot.sessionId, state: "broadcasting")
                        }
                        ARLog.info("Broadcast", "WebRTC start completed session=\(ARLog.sessionPrefix(snapshot.sessionId))")
                    }
                    group.addTask {
                        try await Task.sleep(nanoseconds: 90_000_000_000)
                        throw CastError.answerTimeout
                    }
                    try await group.next()
                    group.cancelAll()
                }
            } catch let error as CastError {
                guard !Task.isCancelled else { return }
                ARLog.error("Broadcast", "failed CastError=\(error.localizedDescription) relay=\(snapshot.signalingHost):\(snapshot.signalingPort)")
                BroadcastNotification.postFailed()
                finishBroadcastWithError(NSError(
                    domain: "AndroidRemote",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "\(error.localizedDescription) (relay \(snapshot.signalingHost):\(snapshot.signalingPort))"]
                ))
            } catch {
                guard !Task.isCancelled else { return }
                ARLog.error("Broadcast", "failed error=\(error.localizedDescription)")
                BroadcastNotification.postFailed()
                finishBroadcastWithError(NSError(
                    domain: "AndroidRemote",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "Broadcast failed: \(error.localizedDescription)"]
                ))
            }
        }
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {}

    override func broadcastFinished() {
        ARLog.info("Broadcast", "broadcastFinished")
        tearDown()
        BroadcastNotification.postFinished()
    }

    /// "Stop Casting" in the app. Only the extension can end a system broadcast, and the only API
    /// for it takes an error, so iOS shows this message to the user.
    private func stopRequestedByApp() {
        guard stopObserver != nil else { return }
        ARLog.info("Broadcast", "stop requested by app")
        tearDown()
        finishBroadcastWithError(NSError(
            domain: "AndroidRemote",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "You stopped casting."]
        ))
    }

    private func tearDown() {
        stopObserver = nil
        startTask?.cancel()
        startTask = nil
        isStreaming = false
        webRtcEngine?.stop()
        webRtcEngine = nil
#if canImport(WebRTC)
        ReplayKitAudioDevice.shared.terminateDevice()
#endif
        ARLog.clearRelay()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        switch sampleBufferType {
        case .video:
            guard isStreaming else { return }
            webRtcEngine?.pushVideoSample(sampleBuffer)
        case .audioApp, .audioMic:
            // Audio is disabled for now — video-only broadcast.
            break
        @unknown default:
            break
        }
    }
}
