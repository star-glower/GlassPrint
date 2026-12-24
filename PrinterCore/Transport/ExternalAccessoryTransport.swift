#if canImport(ExternalAccessory)
import ExternalAccessory
import Foundation

/// Raw ESC/POS transport over Bluetooth Classic MFi (`ExternalAccessory` framework)
/// using the standard `"com.epson.escpos"` protocol string for Epson TM-m30 printers.
///
/// All `InputStream` and `OutputStream` operations run exclusively on a dedicated
/// background `Thread` with its own `RunLoop` and `StreamDelegate`. Shared state
/// between callers and the stream thread is protected by an `NSLock`-backed box.
public final class ExternalAccessoryTransport: PrinterTransport, @unchecked Sendable {
    public static let epsonProtocolString = "com.epson.escpos"

    public let endpoint: PrinterEndpoint

    private let chunkSize: Int
    private let chunkDelayMs: Int
    private let connectTimeoutSeconds: Double
    private let ioTimeoutSeconds: Double
    private let writeStallTimeoutSeconds: Double
    private let state = LockedBox(TransportState())

    private struct TransportState {
        var worker: StreamWorker?
        var sessionID: UUID?
        var disconnectObserver: (any NSObjectProtocol)?
        var isConnected = false
    }

    public init(
        endpoint: PrinterEndpoint,
        chunkSize: Int = 512,
        chunkDelayMs: Int = 12
    ) {
        self.endpoint = endpoint
        self.chunkSize = max(64, min(chunkSize, 4096))
        self.chunkDelayMs = max(0, chunkDelayMs)
        self.connectTimeoutSeconds = 5.0
        self.ioTimeoutSeconds = 2.5
        self.writeStallTimeoutSeconds = 10.0
    }

    deinit {
        let teardown = state.withLock { s -> (StreamWorker?, (any NSObjectProtocol)?) in
            let w = s.worker
            let observer = s.disconnectObserver
            s.worker = nil
            s.sessionID = nil
            s.disconnectObserver = nil
            s.isConnected = false
            return (w, observer)
        }
        if let observer = teardown.1 {
            NotificationCenter.default.removeObserver(observer)
        }
        teardown.0?.requestStop(error: PrinterTransportError.notConnected)
    }

    public var isConnected: Bool {
        get async {
            state.withLock { $0.isConnected }
        }
    }

    /// Queries currently connected MFi accessories that advertise `"com.epson.escpos"`.
    public static func connectedEpsonAccessories() -> [PrinterEndpoint] {
        let accessories = EAAccessoryManager.shared().connectedAccessories
        return accessories
            .filter { $0.protocolStrings.contains(epsonProtocolString) }
            .map { accessory in
                let fallbackModel = accessory.modelNumber.isEmpty ? "Epson TM-m30" : accessory.modelNumber
                let displayName = accessory.name.isEmpty ? fallbackModel : accessory.name
                let serial = accessory.serialNumber.isEmpty ? nil : accessory.serialNumber
                return PrinterEndpoint.bluetooth(
                    name: displayName,
                    connectionID: accessory.connectionID,
                    serialNumber: serial,
                    modelName: fallbackModel
                )
            }
    }

    /// Presents iOS's built-in Bluetooth accessory picker to pair an Epson TM-m30.
    /// Treats `.alreadyConnected` as success and throws readable errors on cancel or not found.
    @available(iOSApplicationExtension, unavailable, message: "Bluetooth accessory picker cannot be presented from an app extension.")
    @MainActor
    public static func presentBluetoothAccessoryPicker() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let guardBox = OneShotResumeGuard()
            EAAccessoryManager.shared().showBluetoothAccessoryPicker(withNameFilter: nil) { error in
                guard guardBox.tryClaim() else { return }

                guard let error else {
                    continuation.resume()
                    return
                }

                let nsError = error as NSError
                if nsError.domain == EABluetoothAccessoryPickerErrorDomain,
                   let code = EABluetoothAccessoryPickerError.Code(rawValue: nsError.code) {
                    switch code {
                    case .alreadyConnected:
                        continuation.resume()
                    case .resultCancelled:
                        continuation.resume(throwing: PrinterTransportError.cancelled)
                    case .resultNotFound:
                        continuation.resume(throwing: PrinterTransportError.accessoryNotFound)
                    case .resultFailed:
                        continuation.resume(
                            throwing: PrinterTransportError.connectionFailed(
                                "Bluetooth accessory pairing failed. Confirm the Epson TM-m30 is powered on and ready to pair."
                            )
                        )
                    @unknown default:
                        continuation.resume(
                            throwing: PrinterTransportError.connectionFailed(nsError.localizedDescription)
                        )
                    }
                    return
                }

                continuation.resume(
                    throwing: PrinterTransportError.connectionFailed(error.localizedDescription)
                )
            }
        }
    }

    public func connect() async throws {
        let alreadyConnected = state.withLock { $0.isConnected }
        if alreadyConnected {
            return
        }

        // Ensure any stale worker or observer is torn down before opening a new session.
        await disconnect()

        guard let accessory = findMatchingAccessory() else {
            throw PrinterTransportError.accessoryNotFound
        }

        guard let session = EASession(accessory: accessory, forProtocol: Self.epsonProtocolString),
              let inputStream = session.inputStream,
              let outputStream = session.outputStream else {
            throw PrinterTransportError.accessorySessionFailed
        }

        let targetConnectionID = accessory.connectionID
        let sessionID = UUID()

        EAAccessoryManager.shared().registerForLocalNotifications()

        let worker = StreamWorker(
            session: session,
            inputStream: inputStream,
            outputStream: outputStream,
            chunkSize: chunkSize,
            chunkDelayMs: chunkDelayMs,
            connectTimeoutSeconds: connectTimeoutSeconds,
            ioTimeoutSeconds: ioTimeoutSeconds,
            writeStallTimeoutSeconds: writeStallTimeoutSeconds,
            onUnexpectedDisconnect: { [weak self] in
                self?.handleUnexpectedDisconnect(sessionID: sessionID)
            }
        )

        let observer = NotificationCenter.default.addObserver(
            forName: .EAAccessoryDidDisconnect,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let disconnectedID = (notification.userInfo?[EAAccessoryKey] as? EAAccessory)?.connectionID
            guard disconnectedID == nil || disconnectedID == targetConnectionID else {
                return
            }
            self?.handleAccessoryDidDisconnect(sessionID: sessionID)
        }

        state.withLock { s in
            s.worker = worker
            s.sessionID = sessionID
            s.disconnectObserver = observer
            s.isConnected = false
        }

        do {
            try await worker.startAndAwaitOpen()
            let stillActive = state.withLock { s -> Bool in
                guard s.sessionID == sessionID, s.worker === worker else {
                    return false
                }
                s.isConnected = true
                return true
            }
            if !stillActive {
                await worker.stopAndWait(error: PrinterTransportError.cancelled)
                throw PrinterTransportError.cancelled
            }
        } catch {
            let cleanup = state.withLock { s -> (StreamWorker?, (any NSObjectProtocol)?) in
                guard s.sessionID == sessionID else {
                    return (nil, nil)
                }
                let w = s.worker
                let obs = s.disconnectObserver
                s.worker = nil
                s.sessionID = nil
                s.disconnectObserver = nil
                s.isConnected = false
                return (w, obs)
            }
            if let obs = cleanup.1 {
                NotificationCenter.default.removeObserver(obs)
            }
            await cleanup.0?.stopAndWait(error: error)
            throw error
        }
    }

    public func disconnect() async {
        let teardown = state.withLock { s -> (StreamWorker?, (any NSObjectProtocol)?) in
            let w = s.worker
            let obs = s.disconnectObserver
            s.worker = nil
            s.sessionID = nil
            s.disconnectObserver = nil
            s.isConnected = false
            return (w, obs)
        }
        if let obs = teardown.1 {
            NotificationCenter.default.removeObserver(obs)
        }
        if let worker = teardown.0 {
            await worker.stopAndWait(error: PrinterTransportError.notConnected)
        }
    }

    public func send(_ data: Data, onProgress: (@Sendable (Int, Int) -> Void)?) async throws {
        guard let worker = activeWorker() else {
            throw PrinterTransportError.notConnected
        }

        if data.isEmpty {
            onProgress?(0, 0)
            return
        }

        try await worker.write(data: data, onProgress: onProgress)
    }

    public func queryStatus() async throws -> PrinterHealthStatus {
        guard let worker = activeWorker() else {
            throw PrinterTransportError.notConnected
        }

        return try await worker.queryRealTimeStatus()
    }

    private func activeWorker() -> StreamWorker? {
        state.withLock { s in
            guard s.isConnected else { return nil }
            return s.worker
        }
    }

    private func findMatchingAccessory() -> EAAccessory? {
        let candidates = EAAccessoryManager.shared().connectedAccessories.filter {
            $0.protocolStrings.contains(Self.epsonProtocolString)
        }

        if let connectionID = endpoint.accessoryConnectionID,
           let match = candidates.first(where: { $0.connectionID == connectionID }) {
            return match
        }

        if let serial = endpoint.serialNumber, !serial.isEmpty,
           let match = candidates.first(where: { $0.serialNumber == serial }) {
            return match
        }

        return nil
    }

    private func handleAccessoryDidDisconnect(sessionID: UUID) {
        let teardown = state.withLock { s -> (StreamWorker?, (any NSObjectProtocol)?) in
            guard s.sessionID == sessionID else { return (nil, nil) }
            let w = s.worker
            let obs = s.disconnectObserver
            s.worker = nil
            s.sessionID = nil
            s.disconnectObserver = nil
            s.isConnected = false
            return (w, obs)
        }
        if let obs = teardown.1 {
            NotificationCenter.default.removeObserver(obs)
        }
        teardown.0?.requestStop(error: PrinterTransportError.notConnected)
    }

    private func handleUnexpectedDisconnect(sessionID: UUID) {
        let observer = state.withLock { s -> (any NSObjectProtocol)? in
            guard s.sessionID == sessionID else { return nil }
            let obs = s.disconnectObserver
            s.worker = nil
            s.sessionID = nil
            s.disconnectObserver = nil
            s.isConnected = false
            return obs
        }
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

// MARK: - Lock-Protected Concurrency Primitives

private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ initialValue: Value) {
        self.value = initialValue
    }

    func withLock<R>(_ body: (inout Value) throws -> R) rethrows -> R {
        try lock.withLock {
            try body(&value)
        }
    }
}

private final class OneShotResumeGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func tryClaim() -> Bool {
        lock.withLock {
            guard !claimed else { return false }
            claimed = true
            return true
        }
    }
}

// MARK: - Dedicated RunLoop Stream Worker

private final class StreamWorker: NSObject, StreamDelegate, @unchecked Sendable {
    private final class StreamThread: Thread, @unchecked Sendable {
        private let body: @Sendable () -> Void

        init(name: String, body: @escaping @Sendable () -> Void) {
            self.body = body
            super.init()
            self.name = name
            self.qualityOfService = .userInitiated
        }

        override func main() {
            body()
        }
    }

    private struct WriteOperation {
        let id: UUID
        let bytes: [UInt8]
        var offset: Int
        var nextAllowedWriteTime: Date
        var lastProgressTime: Date
        let onProgress: (@Sendable (Int, Int) -> Void)?
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct StatusOperation {
        static let requests: [RealTimeStatusRequest] = [
            .printerStatus,
            .offlineCause,
            .errorCause,
            .paperSensor
        ]

        let id: UUID
        let deadline: Date
        var didDrainInitialInput: Bool
        var requestIndex: Int
        var commandOffset: Int
        var commandSent: Bool
        var validResponseBytes: [UInt8]
        var collectedStatusBytes: [UInt8]
        let continuation: CheckedContinuation<PrinterHealthStatus, any Error>
    }

    private struct WorkerState {
        var shouldKeepRunning = true
        var isRunning = false
        var hasStarted = false
        var hasFinished = false
        var isOpen = false
        var inputOpen = false
        var outputOpen = false
        var unexpectedDisconnectError: (any Error)?
        var runLoop: CFRunLoop?
        var openWaiter: CheckedContinuation<Void, any Error>?
        var openDeadline: Date?
        var pendingWrite: WriteOperation?
        var pendingStatus: StatusOperation?
        var stopWaiters: [CheckedContinuation<Void, Never>] = []
    }

    // Owned exclusively by the dedicated stream thread from thread start until cleanup.
    private let session: EASession
    private let inputStream: InputStream
    private let outputStream: OutputStream

    private let chunkSize: Int
    private let chunkDelaySeconds: TimeInterval
    private let connectTimeoutSeconds: Double
    private let ioTimeoutSeconds: Double
    private let writeStallTimeoutSeconds: Double
    private let onUnexpectedDisconnect: @Sendable () -> Void
    private let state = LockedBox(WorkerState())

    init(
        session: EASession,
        inputStream: InputStream,
        outputStream: OutputStream,
        chunkSize: Int,
        chunkDelayMs: Int,
        connectTimeoutSeconds: Double,
        ioTimeoutSeconds: Double,
        writeStallTimeoutSeconds: Double,
        onUnexpectedDisconnect: @escaping @Sendable () -> Void
    ) {
        self.session = session
        self.inputStream = inputStream
        self.outputStream = outputStream
        self.chunkSize = chunkSize
        self.chunkDelaySeconds = Double(chunkDelayMs) / 1000.0
        self.connectTimeoutSeconds = connectTimeoutSeconds
        self.ioTimeoutSeconds = ioTimeoutSeconds
        self.writeStallTimeoutSeconds = writeStallTimeoutSeconds
        self.onUnexpectedDisconnect = onUnexpectedDisconnect
        super.init()
    }

    func startAndAwaitOpen() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let shouldSpawn = state.withLock { s -> Bool in
                    guard !s.hasStarted, s.shouldKeepRunning else {
                        return false
                    }
                    s.hasStarted = true
                    s.isRunning = true
                    s.openWaiter = continuation
                    s.openDeadline = Date().addingTimeInterval(connectTimeoutSeconds)
                    return true
                }

                guard shouldSpawn else {
                    continuation.resume(throwing: PrinterTransportError.cancelled)
                    return
                }

                let thread = StreamThread(name: "com.glassprint.ea-stream") {
                    self.runStreamLoop()
                }
                thread.start()
            }
        } onCancel: {
            requestStop(error: PrinterTransportError.cancelled)
        }
    }

    func write(data: Data, onProgress: (@Sendable (Int, Int) -> Void)?) async throws {
        let operationID = UUID()
        let bytes = Array(data)

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let result = state.withLock { s -> (error: (any Error)?, runLoop: CFRunLoop?) in
                    guard s.shouldKeepRunning, s.isRunning, s.isOpen else {
                        return (PrinterTransportError.notConnected, nil)
                    }
                    guard s.pendingWrite == nil, s.pendingStatus == nil else {
                        return (PrinterTransportError.writeFailed("Bluetooth accessory transport is busy."), nil)
                    }
                    let now = Date()
                    s.pendingWrite = WriteOperation(
                        id: operationID,
                        bytes: bytes,
                        offset: 0,
                        nextAllowedWriteTime: now,
                        lastProgressTime: now,
                        onProgress: onProgress,
                        continuation: continuation
                    )
                    return (nil, s.runLoop)
                }

                if let error = result.error {
                    continuation.resume(throwing: error)
                } else if let rl = result.runLoop {
                    CFRunLoopStop(rl)
                }
            }
        } onCancel: {
            cancelWrite(id: operationID)
        }
    }

    func queryRealTimeStatus() async throws -> PrinterHealthStatus {
        let operationID = UUID()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<PrinterHealthStatus, any Error>) in
                let result = state.withLock { s -> (error: (any Error)?, runLoop: CFRunLoop?) in
                    guard s.shouldKeepRunning, s.isRunning, s.isOpen else {
                        return (PrinterTransportError.notConnected, nil)
                    }
                    guard s.pendingWrite == nil, s.pendingStatus == nil else {
                        return (PrinterTransportError.writeFailed("Bluetooth accessory transport is busy."), nil)
                    }
                    s.pendingStatus = StatusOperation(
                        id: operationID,
                        deadline: Date().addingTimeInterval(ioTimeoutSeconds),
                        didDrainInitialInput: false,
                        requestIndex: 0,
                        commandOffset: 0,
                        commandSent: false,
                        validResponseBytes: [],
                        collectedStatusBytes: [],
                        continuation: continuation
                    )
                    return (nil, s.runLoop)
                }

                if let error = result.error {
                    continuation.resume(throwing: error)
                } else if let rl = result.runLoop {
                    CFRunLoopStop(rl)
                }
            }
        } onCancel: {
            cancelStatus(id: operationID)
        }
    }

    func requestStop(error: any Error) {
        let pending = state.withLock { s -> (
            runLoop: CFRunLoop?,
            openWaiter: CheckedContinuation<Void, any Error>?,
            writeWaiter: CheckedContinuation<Void, any Error>?,
            statusWaiter: CheckedContinuation<PrinterHealthStatus, any Error>?
        ) in
            s.shouldKeepRunning = false
            s.isOpen = false
            let openWaiter = s.openWaiter
            s.openWaiter = nil
            s.openDeadline = nil
            let writeWaiter = s.pendingWrite?.continuation
            s.pendingWrite = nil
            let statusWaiter = s.pendingStatus?.continuation
            s.pendingStatus = nil
            return (s.runLoop, openWaiter, writeWaiter, statusWaiter)
        }

        pending.openWaiter?.resume(throwing: error)
        pending.writeWaiter?.resume(throwing: error)
        pending.statusWaiter?.resume(throwing: error)

        if let rl = pending.runLoop {
            CFRunLoopStop(rl)
        }
    }

    func stopAndWait(error: any Error) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let pending = state.withLock { s -> (
                resumeImmediately: Bool,
                runLoop: CFRunLoop?,
                openWaiter: CheckedContinuation<Void, any Error>?,
                writeWaiter: CheckedContinuation<Void, any Error>?,
                statusWaiter: CheckedContinuation<PrinterHealthStatus, any Error>?
            ) in
                s.shouldKeepRunning = false
                s.isOpen = false
                let openWaiter = s.openWaiter
                s.openWaiter = nil
                s.openDeadline = nil
                let writeWaiter = s.pendingWrite?.continuation
                s.pendingWrite = nil
                let statusWaiter = s.pendingStatus?.continuation
                s.pendingStatus = nil

                if !s.hasStarted || s.hasFinished {
                    return (true, nil, openWaiter, writeWaiter, statusWaiter)
                }
                s.stopWaiters.append(continuation)
                return (false, s.runLoop, openWaiter, writeWaiter, statusWaiter)
            }

            pending.openWaiter?.resume(throwing: error)
            pending.writeWaiter?.resume(throwing: error)
            pending.statusWaiter?.resume(throwing: error)

            if let rl = pending.runLoop {
                CFRunLoopStop(rl)
            }
            if pending.resumeImmediately {
                continuation.resume()
            }
        }
    }

    private func failFromStreamEvent(error: (any Error)?, defaultIfOpen: any Error, defaultIfOpening: any Error) {
        let pending = state.withLock { s -> (
            runLoop: CFRunLoop?,
            openWaiter: CheckedContinuation<Void, any Error>?,
            writeWaiter: CheckedContinuation<Void, any Error>?,
            statusWaiter: CheckedContinuation<PrinterHealthStatus, any Error>?,
            resolvedError: any Error
        ) in
            let resolved = error ?? (s.isOpen ? defaultIfOpen : defaultIfOpening)
            s.unexpectedDisconnectError = resolved
            s.shouldKeepRunning = false
            s.isOpen = false
            let openWaiter = s.openWaiter
            s.openWaiter = nil
            s.openDeadline = nil
            let writeWaiter = s.pendingWrite?.continuation
            s.pendingWrite = nil
            let statusWaiter = s.pendingStatus?.continuation
            s.pendingStatus = nil
            return (s.runLoop, openWaiter, writeWaiter, statusWaiter, resolved)
        }

        pending.openWaiter?.resume(throwing: pending.resolvedError)
        pending.writeWaiter?.resume(throwing: pending.resolvedError)
        pending.statusWaiter?.resume(throwing: pending.resolvedError)

        if let rl = pending.runLoop {
            CFRunLoopStop(rl)
        }
    }

    private func cancelWrite(id: UUID) {
        let waiter = state.withLock { s -> CheckedContinuation<Void, any Error>? in
            guard s.pendingWrite?.id == id else { return nil }
            let cont = s.pendingWrite?.continuation
            s.pendingWrite = nil
            return cont
        }
        waiter?.resume(throwing: PrinterTransportError.cancelled)
    }

    private func cancelStatus(id: UUID) {
        let waiter = state.withLock { s -> CheckedContinuation<PrinterHealthStatus, any Error>? in
            guard s.pendingStatus?.id == id else { return nil }
            let cont = s.pendingStatus?.continuation
            s.pendingStatus = nil
            return cont
        }
        waiter?.resume(throwing: PrinterTransportError.cancelled)
    }

    // MARK: RunLoop Thread Execution

    private func runStreamLoop() {
        let runLoop = RunLoop.current
        let cfRunLoop = runLoop.getCFRunLoop()

        let shouldProceed = state.withLock { s -> Bool in
            s.runLoop = cfRunLoop
            return s.shouldKeepRunning
        }

        guard shouldProceed else {
            finishAndCleanup(runLoop: nil, notifyDisconnect: false, error: PrinterTransportError.notConnected)
            return
        }

        inputStream.delegate = self
        outputStream.delegate = self
        inputStream.schedule(in: runLoop, forMode: .default)
        outputStream.schedule(in: runLoop, forMode: .default)
        inputStream.open()
        outputStream.open()

        var exitError: (any Error)?
        var unexpectedDisconnect = false

        while state.withLock({ $0.shouldKeepRunning }) {
            autoreleasepool {
                if let failure = checkStreamLifecycleOnThread() {
                    exitError = failure
                    unexpectedDisconnect = true
                    state.withLock { $0.shouldKeepRunning = false }
                    return
                }

                let didWork = processPendingOperationsOnThread()
                guard state.withLock({ $0.shouldKeepRunning }) else { return }

                let deadline = nextLoopDeadline()
                let start = Date()
                _ = runLoop.run(mode: .default, before: deadline)

                // Guard against tight spinning if a stream source fails to park the run loop.
                if !didWork && Date().timeIntervalSince(start) < 0.002 && deadline.timeIntervalSinceNow > 0.005 {
                    Thread.sleep(forTimeInterval: 0.005)
                }
            }
        }

        // Keep session referenced until cleanup completes.
        _ = session
        let recordedUnexpected = state.withLock { $0.unexpectedDisconnectError }
        let finalUnexpected = unexpectedDisconnect || recordedUnexpected != nil
        let finalError = exitError ?? recordedUnexpected ?? PrinterTransportError.notConnected
        finishAndCleanup(
            runLoop: runLoop,
            notifyDisconnect: finalUnexpected,
            error: finalError
        )
    }

    private func finishAndCleanup(runLoop: RunLoop?, notifyDisconnect: Bool, error: any Error) {
        if let runLoop {
            inputStream.delegate = nil
            outputStream.delegate = nil
            inputStream.remove(from: runLoop, forMode: .default)
            outputStream.remove(from: runLoop, forMode: .default)
            inputStream.close()
            outputStream.close()
        }

        let waiters = state.withLock { s -> (
            openWaiter: CheckedContinuation<Void, any Error>?,
            writeWaiter: CheckedContinuation<Void, any Error>?,
            statusWaiter: CheckedContinuation<PrinterHealthStatus, any Error>?,
            stopWaiters: [CheckedContinuation<Void, Never>]
        ) in
            s.shouldKeepRunning = false
            s.isRunning = false
            s.hasFinished = true
            s.isOpen = false
            s.runLoop = nil
            let openWaiter = s.openWaiter
            s.openWaiter = nil
            s.openDeadline = nil
            let writeWaiter = s.pendingWrite?.continuation
            s.pendingWrite = nil
            let statusWaiter = s.pendingStatus?.continuation
            s.pendingStatus = nil
            let stopWaiters = s.stopWaiters
            s.stopWaiters.removeAll()
            return (openWaiter, writeWaiter, statusWaiter, stopWaiters)
        }

        waiters.openWaiter?.resume(throwing: error)
        waiters.writeWaiter?.resume(throwing: error)
        waiters.statusWaiter?.resume(throwing: error)

        if notifyDisconnect {
            onUnexpectedDisconnect()
        }

        for waiter in waiters.stopWaiters {
            waiter.resume()
        }
    }

    private func checkStreamLifecycleOnThread() -> (any Error)? {
        let now = Date()

        let inputStatus = inputStream.streamStatus
        let outputStatus = outputStream.streamStatus

        if inputStatus == .error || outputStatus == .error {
            let message = outputStream.streamError?.localizedDescription
                ?? inputStream.streamError?.localizedDescription
                ?? "Bluetooth accessory stream encountered an error."
            let wasOpen = state.withLock { $0.isOpen }
            return wasOpen
                ? PrinterTransportError.connectionFailed(message)
                : PrinterTransportError.accessorySessionFailed
        }

        if inputStatus == .closed || outputStatus == .closed {
            let wasOpen = state.withLock { $0.isOpen }
            return wasOpen
                ? PrinterTransportError.notConnected
                : PrinterTransportError.accessorySessionFailed
        }

        let openOutcome = state.withLock { s -> (completedWaiter: CheckedContinuation<Void, any Error>?, timedOut: Bool) in
            guard !s.isOpen else { return (nil, false) }

            if inputStatus == .open {
                s.inputOpen = true
            }
            if outputStatus == .open {
                s.outputOpen = true
            }

            if s.inputOpen && s.outputOpen {
                s.isOpen = true
                s.openDeadline = nil
                let waiter = s.openWaiter
                s.openWaiter = nil
                return (waiter, false)
            }

            if let deadline = s.openDeadline, now >= deadline {
                s.openDeadline = nil
                return (nil, true)
            }

            return (nil, false)
        }

        if let waiter = openOutcome.completedWaiter {
            waiter.resume()
        }

        if openOutcome.timedOut {
            return PrinterTransportError.connectionTimeout
        }

        return nil
    }

    @discardableResult
    private func processPendingOperationsOnThread() -> Bool {
        var didWork = false
        if processPendingWriteOnThread() {
            didWork = true
        }
        if processPendingStatusOnThread() {
            didWork = true
        }
        return didWork
    }

    private func processPendingWriteOnThread() -> Bool {
        let now = Date()

        let snapshot = state.withLock { $0.pendingWrite }
        guard var op = snapshot else { return false }

        if now.timeIntervalSince(op.lastProgressTime) >= writeStallTimeoutSeconds {
            let waiter = state.withLock { s -> CheckedContinuation<Void, any Error>? in
                guard s.pendingWrite?.id == op.id else { return nil }
                let cont = s.pendingWrite?.continuation
                s.pendingWrite = nil
                return cont
            }
            waiter?.resume(
                throwing: PrinterTransportError.writeFailed(
                    "Timed out waiting for Bluetooth accessory output buffer."
                )
            )
            return true
        }

        guard now >= op.nextAllowedWriteTime, outputStream.hasSpaceAvailable else {
            return false
        }

        let remaining = op.bytes.count - op.offset
        guard remaining > 0 else {
            let waiter = state.withLock { s -> CheckedContinuation<Void, any Error>? in
                guard s.pendingWrite?.id == op.id else { return nil }
                let cont = s.pendingWrite?.continuation
                s.pendingWrite = nil
                return cont
            }
            waiter?.resume()
            return true
        }

        let toWrite = min(chunkSize, remaining)
        let written = op.bytes.withUnsafeBufferPointer { buffer -> Int in
            guard let base = buffer.baseAddress else { return 0 }
            return outputStream.write(base.advanced(by: op.offset), maxLength: toWrite)
        }

        if written > 0 {
            op.offset += written
            op.lastProgressTime = Date()
            let total = op.bytes.count
            let completed = op.offset >= total
            let currentOffset = op.offset
            let progressCallback = op.onProgress

            let update = state.withLock { s -> (completedWaiter: CheckedContinuation<Void, any Error>?, isActive: Bool) in
                guard s.pendingWrite?.id == op.id else { return (nil, false) }
                if completed {
                    let cont = s.pendingWrite?.continuation
                    s.pendingWrite = nil
                    return (cont, true)
                }
                op.nextAllowedWriteTime = Date().addingTimeInterval(chunkDelaySeconds)
                s.pendingWrite = op
                return (nil, true)
            }

            if update.isActive {
                progressCallback?(currentOffset, total)
            }
            update.completedWaiter?.resume()
            return true
        } else if written < 0 {
            let message = outputStream.streamError?.localizedDescription
                ?? "External accessory write failed."
            let waiter = state.withLock { s -> CheckedContinuation<Void, any Error>? in
                guard s.pendingWrite?.id == op.id else { return nil }
                let cont = s.pendingWrite?.continuation
                s.pendingWrite = nil
                return cont
            }
            waiter?.resume(throwing: PrinterTransportError.writeFailed(message))
            return true
        }

        return false
    }

    private func processPendingStatusOnThread() -> Bool {
        let now = Date()

        guard var op = state.withLock({ $0.pendingStatus }) else {
            return false
        }

        if now >= op.deadline {
            let received = op.collectedStatusBytes.count
            let waiter = state.withLock { s -> CheckedContinuation<PrinterHealthStatus, any Error>? in
                guard s.pendingStatus?.id == op.id else { return nil }
                let cont = s.pendingStatus?.continuation
                s.pendingStatus = nil
                return cont
            }
            waiter?.resume(
                throwing: PrinterTransportError.readFailed(
                    "Timed out waiting for TM-m30 real-time status response (\(received)/4 bytes)."
                )
            )
            return true
        }

        var didWork = false

        // Drain stale bytes once before issuing DLE EOT 1..4 so responses stay aligned.
        if !op.didDrainInitialInput {
            drainStaleInputBytes(maxBytes: 1024)
            op.didDrainInitialInput = true
            didWork = true
        }

        // Write the next DLE EOT n command when ready.
        if op.requestIndex < StatusOperation.requests.count && !op.commandSent {
            let command = StatusOperation.requests[op.requestIndex].commandBytes
            if outputStream.hasSpaceAvailable {
                let remaining = command.count - op.commandOffset
                let written = command.withUnsafeBufferPointer { buffer -> Int in
                    guard let base = buffer.baseAddress else { return 0 }
                    return outputStream.write(base.advanced(by: op.commandOffset), maxLength: remaining)
                }

                if written > 0 {
                    op.commandOffset += written
                    if op.commandOffset >= command.count {
                        op.commandSent = true
                        op.commandOffset = 0
                    }
                    didWork = true
                } else if written < 0 {
                    let message = outputStream.streamError?.localizedDescription
                        ?? "Failed to send DLE EOT status query."
                    let waiter = state.withLock { s -> CheckedContinuation<PrinterHealthStatus, any Error>? in
                        guard s.pendingStatus?.id == op.id else { return nil }
                        let cont = s.pendingStatus?.continuation
                        s.pendingStatus = nil
                        return cont
                    }
                    waiter?.resume(throwing: PrinterTransportError.writeFailed(message))
                    return true
                }
            }
        }

        // Read any incoming status bytes and filter using ESCPOSStatusParser.isValidStatusByte.
        if inputStream.hasBytesAvailable {
            var temp = [UInt8](repeating: 0, count: 64)
            while inputStream.hasBytesAvailable {
                let count = temp.withUnsafeMutableBufferPointer { buffer -> Int in
                    guard let base = buffer.baseAddress else { return -1 }
                    return inputStream.read(base, maxLength: buffer.count)
                }
                if count > 0 {
                    for index in 0..<count {
                        let byte = temp[index]
                        if ESCPOSStatusParser.isValidStatusByte(byte) {
                            op.validResponseBytes.append(byte)
                        }
                    }
                    didWork = true
                } else if count < 0 {
                    let message = inputStream.streamError?.localizedDescription
                        ?? "Failed to read TM-m30 status bytes."
                    let waiter = state.withLock { s -> CheckedContinuation<PrinterHealthStatus, any Error>? in
                        guard s.pendingStatus?.id == op.id else { return nil }
                        let cont = s.pendingStatus?.continuation
                        s.pendingStatus = nil
                        return cont
                    }
                    waiter?.resume(throwing: PrinterTransportError.readFailed(message))
                    return true
                } else {
                    break
                }
            }
        }

        // Match valid bytes sequentially to DLE EOT 1..4 requests.
        while op.commandSent, !op.validResponseBytes.isEmpty, op.collectedStatusBytes.count < 4 {
            let validByte = op.validResponseBytes.removeFirst()
            op.collectedStatusBytes.append(validByte)
            op.requestIndex += 1
            op.commandSent = false
            op.commandOffset = 0
            didWork = true
        }

        if op.collectedStatusBytes.count == 4 {
            let bytes = op.collectedStatusBytes
            let waiter = state.withLock { s -> CheckedContinuation<PrinterHealthStatus, any Error>? in
                guard s.pendingStatus?.id == op.id else { return nil }
                let cont = s.pendingStatus?.continuation
                s.pendingStatus = nil
                return cont
            }
            if let status = ESCPOSStatusParser.parse(
                printerByte: bytes[0],
                offlineByte: bytes[1],
                errorByte: bytes[2],
                paperByte: bytes[3]
            ) {
                waiter?.resume(returning: status)
            } else {
                waiter?.resume(
                    throwing: PrinterTransportError.readFailed(
                        "Received invalid status bytes from TM-m30."
                    )
                )
            }
            return true
        }

        state.withLock { s in
            if s.pendingStatus?.id == op.id {
                s.pendingStatus = op
            }
        }
        return didWork
    }

    private func drainStaleInputBytes(maxBytes: Int) {
        var drained = 0
        var scratch = [UInt8](repeating: 0, count: 128)
        while inputStream.hasBytesAvailable && drained < maxBytes {
            let limit = min(scratch.count, maxBytes - drained)
            let count = scratch.withUnsafeMutableBufferPointer { buffer -> Int in
                guard let base = buffer.baseAddress else { return -1 }
                return inputStream.read(base, maxLength: limit)
            }
            if count <= 0 {
                break
            }
            drained += count
        }
    }

    private func nextLoopDeadline() -> Date {
        let now = Date()
        let idleCap = now.addingTimeInterval(0.08)

        return state.withLock { s in
            var earliest = idleCap
            if let openDeadline = s.openDeadline, openDeadline < earliest {
                earliest = openDeadline
            }
            if let write = s.pendingWrite {
                if write.nextAllowedWriteTime < earliest {
                    earliest = write.nextAllowedWriteTime
                }
                let stallDeadline = write.lastProgressTime.addingTimeInterval(writeStallTimeoutSeconds)
                if stallDeadline < earliest {
                    earliest = stallDeadline
                }
            }
            if let status = s.pendingStatus {
                if !status.didDrainInitialInput ||
                    (!status.commandSent && status.requestIndex < StatusOperation.requests.count) {
                    return now
                }
                if status.deadline < earliest {
                    earliest = status.deadline
                }
            }
            return max(now, earliest)
        }
    }

    // MARK: StreamDelegate

    func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
        if eventCode.contains(.openCompleted) {
            state.withLock { s in
                if aStream === inputStream {
                    s.inputOpen = true
                } else if aStream === outputStream {
                    s.outputOpen = true
                }
            }
            _ = checkStreamLifecycleOnThread()
            _ = processPendingOperationsOnThread()
        }

        if eventCode.contains(.hasBytesAvailable), aStream === inputStream {
            _ = processPendingStatusOnThread()
        }

        if eventCode.contains(.hasSpaceAvailable), aStream === outputStream {
            _ = processPendingWriteOnThread()
            _ = processPendingStatusOnThread()
        }

        if eventCode.contains(.errorOccurred) {
            let message = aStream.streamError?.localizedDescription ?? "Bluetooth accessory stream failed."
            failFromStreamEvent(
                error: nil,
                defaultIfOpen: PrinterTransportError.connectionFailed(message),
                defaultIfOpening: PrinterTransportError.accessorySessionFailed
            )
            return
        }

        if eventCode.contains(.endEncountered) {
            failFromStreamEvent(
                error: nil,
                defaultIfOpen: PrinterTransportError.notConnected,
                defaultIfOpening: PrinterTransportError.accessorySessionFailed
            )
        }
    }
}
#endif
