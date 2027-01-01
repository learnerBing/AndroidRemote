import SwiftUI

@MainActor
final class CastViewModel: ObservableObject {
    @Published var devices: [CastDevice] = []
    @Published var selectedDevice: CastDevice?
    @Published var pairingCode: String = ""
    // Without this, iOS auto-locks the screen after the default idle timeout during an
    // untouched mirroring session — reported as "the screen recorder turns off on its own" if
    // the user doesn't touch the phone for a while. Disabled only while actively streaming, not
    // for the whole app session, so it doesn't needlessly burn battery outside of active casts.
    @Published var connectionState: ConnectionState = .idle {
        didSet {
            guard oldValue != connectionState else { return }
            UIApplication.shared.isIdleTimerDisabled = (connectionState == .streaming)
        }
    }
    @Published var errorMessage: String?
    @Published var showError = false
    @Published var pairedTVName: String?
    @Published var castSdkReady: Bool = false
    @Published var receivedTvCode: String?

    var canStartCasting: Bool {
        guard selectedDevice != nil else { return false }
        if selectedDevice?.isChromecast == true {
            return true
        }
        return pairingCode.count == 6
    }

    private let discoverDevices = DiscoverDevicesUseCase(repository: CompositeDeviceDiscovery())
    private let signaling = SignalingClient()
    private let sessionRepository = ScreenCastSessionRepositoryImpl()
    private let castSession: CastSessionManaging = CastSessionManager.shared

    private lazy var wiredPairDevice = PairDeviceUseCase(
        signaling: signaling,
        sessionStore: sessionRepository
    )

    private lazy var wiredPairCastDevice = PairCastDeviceUseCase(
        castSession: castSession,
        sessionStore: sessionRepository
    )

    private lazy var observeStatus = ObserveCastStatusUseCase(
        signaling: signaling,
        sessionStore: sessionRepository
    )

    private var discoveryTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    private var pairingPollTask: Task<Void, Never>?
    private var connectTask: Task<Void, Never>?
    private var broadcastStartedObserver: DarwinObserver?
    private var broadcastFinishedObserver: DarwinObserver?

    func onAppear() {
        castSdkReady = castSession.isCastSdkAvailable()
        ARLog.info("Cast", "MirrorCastView.onAppear castSdkReady=\(castSdkReady)")
        discoveryTask = Task {
            await discoverDevices.start()
            for await found in discoverDevices.execute() {
                ARLog.info("Cast", "CastViewModel received \(found.count) device(s): \(found.map(\.name))")
                devices = found
                if connectionState == .discovering || connectionState == .idle {
                    connectionState = found.isEmpty ? .discovering : .idle
                }
            }
        }
        listenForCastPairingCodes()
        observeBroadcast()
    }

    func onDisappear() {
        ARLog.info("Cast", "MirrorCastView.onDisappear")
        discoveryTask?.cancel()
        statusTask?.cancel()
        pairingPollTask?.cancel()
        broadcastStartedObserver = nil
        broadcastFinishedObserver = nil
        discoverDevices.stop()
    }

    func selectDevice(_ device: CastDevice) {
        ARLog.info("Cast", "selectDevice \(device.name) (\(device.kind))")
        selectedDevice = device
        connectionState = .pairing
        receivedTvCode = nil
        if device.isChromecast {
            pairingCode = ""
        }
    }

    func startCast() {
        guard let device = selectedDevice else { return }
        if !device.isChromecast && pairingCode.count != 6 { return }

        connectionState = .connecting
        errorMessage = nil
        // Until this attempt is paired, don't offer the broadcast button or leave an old session
        // behind for the extension to load.
        stopBroadcastAndForgetSession()
        ARLog.info("Cast", "startCast device=\(device.name) isChromecast=\(device.isChromecast)")

        connectTask = Task {
            do {
                if device.isChromecast {
                    // A retry may cause connect(to:) to relaunch the receiver with a brand-new
                    // code — clear the stale display copies so "Code from TV: ..." doesn't keep
                    // showing the old one while the new session is pairing.
                    pairingCode = ""
                    receivedTvCode = nil
                    let session = try await wiredPairCastDevice.execute(device: device)
                    try Task.checkCancellation()
                    ARLog.info("Cast", "startCast succeeded, session=\(ARLog.sessionPrefix(session.sessionId))")
                    pairedTVName = device.name
                    pairingCode = session.pairingCode
                    startStatusPolling()
                } else {
                    let session = try await wiredPairDevice.execute(device: device, pairingCode: pairingCode)
                    pairedTVName = device.name
                    startStatusPolling()
                    _ = session
                }
            } catch {
                guard !Task.isCancelled else { return }
                let message = error.localizedDescription
                ARLog.error("Cast", "startCast failed device=\(device.name): \(message)")
                connectionState = selectedDevice != nil ? .pairing : .idle
                errorMessage = message
                showError = true
            }
        }
    }

    func cancelConnecting() {
        stopBroadcastAndForgetSession()
        castSession.endSession()
        connectionState = selectedDevice != nil ? .pairing : .idle
    }

    func dismissError() {
        showError = false
        errorMessage = nil
        if case .error = connectionState {
            connectionState = selectedDevice != nil ? .pairing : .idle
        }
    }

    private func startStatusPolling() {
        statusTask?.cancel()
        statusTask = Task {
            let connected = (try? await observeStatus.pollUntilConnected()) ?? false
            if connected {
                connectionState = .streaming
            } else if !Task.isCancelled {
                connectionState = .connecting
            }
        }
    }

    private func listenForCastPairingCodes() {
        pairingPollTask?.cancel()
        pairingPollTask = Task {
            while !Task.isCancelled {
                if let code = castSession.latestPairingCode() {
                    receivedTvCode = code
                    if selectedDevice?.isChromecast == true, pairingCode.isEmpty {
                        pairingCode = code
                    }
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    /// Ending the Cast session alone leaves the Broadcast Extension recording the screen.
    private func stopBroadcastAndForgetSession() {
        connectTask?.cancel()
        statusTask?.cancel()
        BroadcastNotification.postStopRequested()
        SessionStore.clear()
        pairedTVName = nil
    }

    private func observeBroadcast() {
        broadcastStartedObserver = BroadcastNotification.observeStarted { [weak self] in
            Task { @MainActor in
                // The first polling run may have timed out before the user started the broadcast.
                guard let self, self.connectionState == .connecting, self.pairedTVName != nil else { return }
                self.startStatusPolling()
            }
        }
        broadcastFinishedObserver = BroadcastNotification.observeFinished { [weak self] in
            Task { @MainActor in
                // Stopped from iOS, not from the app: offer the broadcast button again.
                guard let self, self.connectionState == .streaming else { return }
                self.connectionState = .connecting
                self.startStatusPolling()
            }
        }
    }

    func resetSession() {
        stopBroadcastAndForgetSession()
        castSession.endSession()
        connectionState = .idle
        pairingCode = ""
        receivedTvCode = nil
    }
}
