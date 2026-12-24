import Foundation
#if canImport(Network)
import Network
#endif
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

/// A guided hardware troubleshooting step tailored for the Epson TM-m30 thermal receipt printer.
public struct TroubleshootingStep: Identifiable, Sendable, Equatable {
    public let id: Int
    public let title: String
    public let detail: String
    public let icon: String

    public init(id: Int, title: String, detail: String, icon: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.icon = icon
    }
}

/// Runs connectivity, permission, reachability, and real-time `DLE EOT` health diagnostics for the TM-m30.
public actor PrinterDiagnosticsService {
    public static let epsonMFiProtocol = "com.epson.escpos"

    public static let tmm30SelfTestSteps: [TroubleshootingStep] = [
        TroubleshootingStep(
            id: 1,
            title: "Power OFF the TM-m30",
            detail: "Turn off your Epson TM-m30 (M335B / 112) using the front power button and wait until all status LEDs turn off.",
            icon: "power"
        ),
        TroubleshootingStep(
            id: 2,
            title: "Hold Feed While Powering ON",
            detail: "Press and hold the front Feed button, then press and release the Power button while continuing to hold Feed.",
            icon: "hand.tap.fill"
        ),
        TroubleshootingStep(
            id: 3,
            title: "Release to Print Self-Test",
            detail: "Release the Feed button as soon as printing starts. The Self-Test sheet lists firmware version, interface type, Bluetooth address, and mode.",
            icon: "doc.text.fill"
        ),
        TroubleshootingStep(
            id: 4,
            title: "Press Feed Once More for Network Sheet",
            detail: "While the printer waits after the Self-Test, press the Feed button once more to print the Network Status Sheet (IP address, subnet mask, gateway, and DHCP state).",
            icon: "network"
        )
    ]

    public static let tmm30StatusSheetSteps: [TroubleshootingStep] = [
        TroubleshootingStep(
            id: 1,
            title: "Confirm Power & Paper Roll",
            detail: "Leave the TM-m30 powered ON with 80mm or 58mm thermal paper loaded and the cover latched firmly closed.",
            icon: "checkmark.circle.fill"
        ),
        TroubleshootingStep(
            id: 2,
            title: "Locate the Rear SW Button",
            detail: "Remove the rear cable cover if attached and find the recessed SW (status/reset) button beside the Ethernet/USB ports.",
            icon: "slider.horizontal.3"
        ),
        TroubleshootingStep(
            id: 3,
            title: "Hold Rear SW Button for 3 Seconds",
            detail: "Using a pen tip or paperclip, press and hold the SW button for about 3 seconds, then release. Do not hold longer than 10 seconds to avoid resetting settings.",
            icon: "pin.circle.fill"
        ),
        TroubleshootingStep(
            id: 4,
            title: "Read IP & Bluetooth Mode Sheet",
            detail: "Collect the printed Status Sheet showing the current Ethernet/Wi-Fi IP address, subnet, and Bluetooth pairing mode so you can enter it in GlassPrint.",
            icon: "printer.fill"
        )
    ]

    public init() {}

    public func runDiagnostics(targetEndpoint: PrinterEndpoint?) async -> [DiagnosticsCheckResult] {
        var results: [DiagnosticsCheckResult] = []

        // 1. iOS Local Network permission probe
        results.append(await checkLocalNetworkPermission())

        // 2. Bluetooth MFi accessory status
        let btCheck = checkBluetoothMFiStatus(targetEndpoint: targetEndpoint)
        results.append(btCheck)

        // 3. Raw TCP Port 9100 reachability
        let tcpCheck = await checkTCPReachability(targetEndpoint: targetEndpoint)
        results.append(tcpCheck)

        // 4. Real-time DLE EOT 1..4 status query
        let statusCheck = await checkRealTimeStatus(
            targetEndpoint: targetEndpoint,
            tcpReachable: tcpCheck.status == .pass,
            bluetoothConnected: btCheck.status == .pass
        )
        results.append(statusCheck)

        return results
    }

    // MARK: - Individual Checks

    private func checkLocalNetworkPermission() async -> DiagnosticsCheckResult {
        #if canImport(Network)
        let queue = DispatchQueue(label: "com.glassprint.diagnostics.localnet", qos: .utility)
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(
            for: .bonjour(type: "_pdl-datastream._tcp", domain: nil),
            using: parameters
        )

        enum ProbeOutcome: Sendable {
            case ready
            case policyDenied
            case waiting(String)
            case failed(String)
            case timedOut
        }

        let outcome: ProbeOutcome = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let oneShot = DiagnosticsOneShotContinuation<ProbeOutcome>(continuation)
                let timeoutWork = DispatchWorkItem {
                    oneShot.resume(returning: .timedOut)
                    browser.cancel()
                }
                oneShot.attachTimeout(timeoutWork)

                browser.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        oneShot.resume(returning: .ready)
                        browser.cancel()
                    case .waiting(let error):
                        if Self.isPolicyDenied(error) {
                            oneShot.resume(returning: .policyDenied)
                        } else {
                            oneShot.resume(returning: .waiting(error.localizedDescription))
                        }
                        browser.cancel()
                    case .failed(let error):
                        if Self.isPolicyDenied(error) {
                            oneShot.resume(returning: .policyDenied)
                        } else {
                            oneShot.resume(returning: .failed(error.localizedDescription))
                        }
                        browser.cancel()
                    case .setup, .cancelled:
                        break
                    @unknown default:
                        break
                    }
                }

                queue.asyncAfter(deadline: .now() + 1.5, execute: timeoutWork)
                browser.start(queue: queue)
            }
        } onCancel: {
            browser.cancel()
        }

        switch outcome {
        case .ready:
            return DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .pass,
                detail: "Bonjour browsing for _pdl-datastream._tcp is permitted.",
                remediation: nil
            )
        case .policyDenied:
            return DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .fail,
                detail: "Local Network access was denied by iOS policy (kDNSServiceErr_PolicyDenied).",
                remediation: "Open Settings → Privacy & Security → Local Network and enable GlassPrint. Confirm NSLocalNetworkUsageDescription and NSBonjourServices are present."
            )
        case .waiting(let message):
            return DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .warning,
                detail: "Bonjour browser is waiting: \(message).",
                remediation: "Connect your iPhone to the same Wi-Fi network as the TM-m30 (M335B) and ensure Wi-Fi is not in airplane mode or guest isolation."
            )
        case .failed(let message):
            return DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .fail,
                detail: "Local Network probe failed: \(message).",
                remediation: "Check Wi-Fi connectivity and verify Local Network permission in Settings → GlassPrint."
            )
        case .timedOut:
            return DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .warning,
                detail: "Timed out waiting for Bonjour _pdl-datastream._tcp confirmation.",
                remediation: "If a permission prompt appeared, tap Allow and re-run diagnostics. Otherwise verify Wi-Fi is enabled."
            )
        }
        #else
        return DiagnosticsCheckResult(
            id: "local-network",
            title: "Local Network Permission",
            status: .warning,
            detail: "Network framework is unavailable on this platform.",
            remediation: "Run diagnostics on an iOS device to verify Local Network privacy permission."
        )
        #endif
    }

    private func checkBluetoothMFiStatus(targetEndpoint: PrinterEndpoint?) -> DiagnosticsCheckResult {
        #if canImport(ExternalAccessory)
        let accessories = EAAccessoryManager.shared().connectedAccessories
        let epsonAccessories = accessories.filter { $0.protocolStrings.contains(Self.epsonMFiProtocol) }

        if !epsonAccessories.isEmpty {
            let summary = epsonAccessories.map { accessory in
                let serialSuffix = accessory.serialNumber.isEmpty ? "" : " (S/N \(accessory.serialNumber))"
                return "\(accessory.name)\(serialSuffix)"
            }.joined(separator: ", ")

            return DiagnosticsCheckResult(
                id: "bluetooth-mfi",
                title: "Bluetooth MFi Accessory",
                status: .pass,
                detail: "Detected \(epsonAccessories.count) Epson ESC/POS accessory (\(Self.epsonMFiProtocol)): \(summary).",
                remediation: nil
            )
        }

        let expectsBluetooth = targetEndpoint?.transportType == .bluetoothMFi
        let status: DiagnosticsStatus = expectsBluetooth ? .fail : .warning
        let extraNote = accessories.isEmpty
            ? "No MFi accessories are currently connected."
            : "\(accessories.count) accessory(ies) connected, none advertising \(Self.epsonMFiProtocol)."

        return DiagnosticsCheckResult(
            id: "bluetooth-mfi",
            title: "Bluetooth MFi Accessory",
            status: status,
            detail: extraNote,
            remediation: "For TM-m30 (M335B / 112) Bluetooth models, pair the printer in iOS Settings → Bluetooth first. Confirm Bluetooth Auto-Connect/MFi mode on the Status Sheet (hold rear SW button 3s)."
        )
        #else
        return DiagnosticsCheckResult(
            id: "bluetooth-mfi",
            title: "Bluetooth MFi Accessory",
            status: .warning,
            detail: "ExternalAccessory framework is unavailable on this platform.",
            remediation: "Use an iOS device with MFi hardware to verify Bluetooth connectivity for the TM-m30."
        )
        #endif
    }

    private func checkTCPReachability(targetEndpoint: PrinterEndpoint?) async -> DiagnosticsCheckResult {
        guard let targetEndpoint else {
            return DiagnosticsCheckResult(
                id: "tcp-9100",
                title: "Raw TCP Port 9100",
                status: .pending,
                detail: "No LAN printer target selected.",
                remediation: "Select a discovered TM-m30 or enter its IP address manually (hold the rear SW button 3s to print the IP sheet)."
            )
        }

        switch targetEndpoint.transportType {
        case .simulatorMock:
            return DiagnosticsCheckResult(
                id: "tcp-9100",
                title: "Raw TCP Port 9100",
                status: .pass,
                detail: "Simulator mock transport active; TCP port 9100 probe skipped.",
                remediation: nil
            )
        case .bluetoothMFi:
            return DiagnosticsCheckResult(
                id: "tcp-9100",
                title: "Raw TCP Port 9100",
                status: .pending,
                detail: "Target uses Bluetooth MFi (\(Self.epsonMFiProtocol)); TCP port 9100 check skipped.",
                remediation: nil
            )
        case .lanTCP:
            let host = targetEndpoint.host ?? "unknown"
            let port = targetEndpoint.port ?? 9100
            let start = Date()
            let transport = TCPNetworkTransport(
                endpoint: targetEndpoint,
                connectTimeoutSeconds: 2.5,
                ioTimeoutSeconds: 2.0
            )
            do {
                try await transport.connect()
                let elapsedMs = Int(max(1, (Date().timeIntervalSince(start) * 1000.0).rounded()))
                await transport.disconnect()
                return DiagnosticsCheckResult(
                    id: "tcp-9100",
                    title: "Raw TCP Port 9100",
                    status: .pass,
                    detail: "Connected to \(host):\(port) in \(elapsedMs) ms.",
                    remediation: nil
                )
            } catch let error as PrinterTransportError {
                await transport.disconnect()
                return DiagnosticsCheckResult(
                    id: "tcp-9100",
                    title: "Raw TCP Port 9100",
                    status: .fail,
                    detail: "Failed to reach \(host):\(port): \(error.localizedDescription)",
                    remediation: "Print the TM-m30 Network Status Sheet (hold rear SW button 3s) to verify the IP address, ensure your iPhone is on the same subnet without AP client isolation, and confirm raw TCP port 9100 is open."
                )
            } catch {
                await transport.disconnect()
                return DiagnosticsCheckResult(
                    id: "tcp-9100",
                    title: "Raw TCP Port 9100",
                    status: .fail,
                    detail: "Failed to reach \(host):\(port): \(error.localizedDescription)",
                    remediation: "Verify the TM-m30 (M335B) is powered ON, connected via Ethernet/Wi-Fi, and accepts raw TCP connections on port 9100."
                )
            }
        }
    }

    private func checkRealTimeStatus(
        targetEndpoint: PrinterEndpoint?,
        tcpReachable: Bool,
        bluetoothConnected: Bool
    ) async -> DiagnosticsCheckResult {
        guard let targetEndpoint else {
            return DiagnosticsCheckResult(
                id: "realtime-status",
                title: "Real-Time Status (DLE EOT 1–4)",
                status: .pending,
                detail: "Select a printer target to run a live ESC/POS status query.",
                remediation: nil
            )
        }

        switch targetEndpoint.transportType {
        case .simulatorMock:
            let status = PrinterHealthStatus.simulated(.online)
            return DiagnosticsCheckResult(
                id: "realtime-status",
                title: "Real-Time Status (DLE EOT 1–4)",
                status: .pass,
                detail: "Mock response: \(status.summaryMessage)",
                remediation: nil
            )

        case .bluetoothMFi:
            if bluetoothConnected {
                return DiagnosticsCheckResult(
                    id: "realtime-status",
                    title: "Real-Time Status (DLE EOT 1–4)",
                    status: .pending,
                    detail: "MFi accessory is ready. Live DLE EOT polling runs through the active connection session to avoid interrupting EASession.",
                    remediation: "Connect to the Bluetooth printer from the Printers tab to inspect live cover, paper, and cutter status."
                )
            }
            return DiagnosticsCheckResult(
                id: "realtime-status",
                title: "Real-Time Status (DLE EOT 1–4)",
                status: .fail,
                detail: "Cannot query DLE EOT 1–4 because the TM-m30 Bluetooth MFi accessory is not connected.",
                remediation: "Pair the TM-m30 in iOS Settings → Bluetooth, confirm it appears under External Accessories, then retry."
            )

        case .lanTCP:
            guard tcpReachable else {
                return DiagnosticsCheckResult(
                    id: "realtime-status",
                    title: "Real-Time Status (DLE EOT 1–4)",
                    status: .pending,
                    detail: "Skipped because TCP port 9100 was not reachable.",
                    remediation: "Resolve the TCP port 9100 reachability failure above, then re-run diagnostics."
                )
            }

            let transport = TCPNetworkTransport(
                endpoint: targetEndpoint,
                connectTimeoutSeconds: 3.0,
                ioTimeoutSeconds: 2.0
            )
            do {
                try await transport.connect()
                let status = try await transport.queryStatus()
                await transport.disconnect()

                let rawHex = status.rawBytes.map { String(format: "%02X", $0) }.joined(separator: " ")
                switch status.badge {
                case .online:
                    return DiagnosticsCheckResult(
                        id: "realtime-status",
                        title: "Real-Time Status (DLE EOT 1–4)",
                        status: .pass,
                        detail: "\(status.summaryMessage) [bytes: \(rawHex)]",
                        remediation: nil
                    )
                case .paperNearEnd:
                    return DiagnosticsCheckResult(
                        id: "realtime-status",
                        title: "Real-Time Status (DLE EOT 1–4)",
                        status: .warning,
                        detail: "\(status.summaryMessage) [bytes: \(rawHex)]",
                        remediation: "Keep a spare 80mm (or 58mm with spacer) thermal paper roll ready before starting a large print job."
                    )
                case .coverOpen:
                    return DiagnosticsCheckResult(
                        id: "realtime-status",
                        title: "Real-Time Status (DLE EOT 1–4)",
                        status: .fail,
                        detail: "\(status.summaryMessage) [bytes: \(rawHex)]",
                        remediation: "Close the TM-m30 front or top paper roll cover firmly until it clicks shut."
                    )
                case .paperOut:
                    return DiagnosticsCheckResult(
                        id: "realtime-status",
                        title: "Real-Time Status (DLE EOT 1–4)",
                        status: .fail,
                        detail: "\(status.summaryMessage) [bytes: \(rawHex)]",
                        remediation: "Load an 80mm (or 58mm) direct thermal roll with the coated printing side facing the thermal head, feed 2 cm past the cutter, and latch the cover."
                    )
                case .error, .offline, .disconnected:
                    return DiagnosticsCheckResult(
                        id: "realtime-status",
                        title: "Real-Time Status (DLE EOT 1–4)",
                        status: .fail,
                        detail: "\(status.summaryMessage) [bytes: \(rawHex)]",
                        remediation: "Check the TM-m30 error LED, inspect the auto-cutter for jammed paper, close the cover, and power-cycle the printer if the error persists."
                    )
                }
            } catch {
                await transport.disconnect()
                return DiagnosticsCheckResult(
                    id: "realtime-status",
                    title: "Real-Time Status (DLE EOT 1–4)",
                    status: .fail,
                    detail: "Port 9100 opened, but DLE EOT 1–4 query failed: \(error.localizedDescription)",
                    remediation: "Confirm the device is an ESC/POS Epson TM-m30 (M335B) with real-time status enabled and no other app actively holding the raw TCP print session."
                )
            }
        }
    }

    #if canImport(Network)
    private static let dnsPolicyDeniedCode: Int = -65570 // kDNSServiceErr_PolicyDenied

    private static func isPolicyDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error, Int(code) == dnsPolicyDeniedCode {
            return true
        }
        if case .posix(let code) = error, (code == .EPERM || code == .EACCES) {
            return true
        }
        return false
    }
    #endif
}

private final class DiagnosticsOneShotContinuation<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Never>?
    private var timeoutWork: DispatchWorkItem?

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    func attachTimeout(_ workItem: DispatchWorkItem) {
        lock.lock()
        let shouldCancel = continuation == nil
        if !shouldCancel {
            timeoutWork = workItem
        }
        lock.unlock()
        if shouldCancel {
            workItem.cancel()
        }
    }

    func resume(returning value: Value) {
        let pending = take()
        pending?.resume(returning: value)
    }

    private func take() -> CheckedContinuation<Value, Never>? {
        lock.lock()
        let pending = continuation
        let work = timeoutWork
        continuation = nil
        timeoutWork = nil
        lock.unlock()
        work?.cancel()
        return pending
    }
}
