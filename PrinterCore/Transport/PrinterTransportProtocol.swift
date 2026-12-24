import Foundation

public protocol PrinterTransport: Sendable {
    var endpoint: PrinterEndpoint { get }
    var isConnected: Bool { get async }
    func connect() async throws
    func disconnect() async
    func send(_ data: Data, onProgress: (@Sendable (Int, Int) -> Void)?) async throws
    func queryStatus() async throws -> PrinterHealthStatus
}
