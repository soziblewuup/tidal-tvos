import Foundation
import Network

/// Connects to the Lyngdorf TDAI-1120 TCP control port (84) and listens for
/// real-time pushed volume (`!VOL(...)`) and mute (`!MUTE(...)`) events via `!VERB(1)`.
final class LyngdorfVolumeClient {
    private let queue = DispatchQueue(label: "com.soziblewuup.tidaltv.volume")
    private var connection: NWConnection?
    private var receiveBuffer = ""
    private var currentHost: String?
    private var isStopped = true
    private var onUpdate: ((Int?, Bool?) -> Void)?

    func start(host: String, onUpdate: @escaping (Int?, Bool?) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopLocked()
            let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            self.currentHost = trimmed
            self.onUpdate = onUpdate
            self.isStopped = false
            self.connectLocked(host: trimmed)
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.stopLocked()
        }
    }

    private func stopLocked() {
        isStopped = true
        receiveBuffer = ""
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
    }

    private func connectLocked(host: String) {
        guard !isStopped else { return }

        let endpointHost = NWEndpoint.Host(host)
        let endpointPort = NWEndpoint.Port(integerLiteral: 84)
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 30
        tcpOptions.connectionTimeout = 5
        let params = NWParameters(tls: nil, tcp: tcpOptions)
        let conn = NWConnection(host: endpointHost, port: endpointPort, using: params)
        self.connection = conn
        self.receiveBuffer = ""

        conn.stateUpdateHandler = { [weak self] state in
            guard let self, self.connection === conn, !self.isStopped else { return }
            switch state {
            case .ready:
                // Enable unsolicited push updates and query initial volume + mute.
                self.sendLocked("!VERB(1)\r!VOL?\r!MUTE?\r")
                self.receiveNextLocked(on: conn)
            case .failed, .cancelled:
                self.scheduleReconnectLocked()
            default:
                break
            }
        }

        conn.start(queue: queue)
    }

    private func sendLocked(_ text: String) {
        guard let conn = connection, let data = text.data(using: .ascii) else { return }
        conn.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receiveNextLocked(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self, self.connection === conn, !self.isStopped else { return }

            if let data, !data.isEmpty, let chunk = String(data: data, encoding: .ascii) {
                self.processIncomingLocked(chunk)
            }

            if isComplete || error != nil {
                self.scheduleReconnectLocked()
                return
            }

            self.receiveNextLocked(on: conn)
        }
    }

    private func processIncomingLocked(_ chunk: String) {
        receiveBuffer.append(chunk)
        let normalized = receiveBuffer.replacingOccurrences(of: "\n", with: "\r")
        let parts = normalized.components(separatedBy: "\r")
        guard parts.count > 1 else { return }

        receiveBuffer = parts.last ?? ""
        for line in parts.dropLast() {
            parseLineLocked(line.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func parseLineLocked(_ line: String) {
        guard !line.isEmpty else { return }

        if line.hasPrefix("!VOL("), line.hasSuffix(")") {
            let start = line.index(line.startIndex, offsetBy: 5)
            let end = line.index(before: line.endIndex)
            if let tenths = Int(line[start..<end]) {
                onUpdate?(tenths, nil)
            }
            return
        }

        if line == "!MUTE(ON)" || line == "!MUTEON" {
            onUpdate?(nil, true)
            return
        }

        if line == "!MUTE(OFF)" || line == "!MUTEOFF" {
            onUpdate?(nil, false)
            return
        }
    }

    private func scheduleReconnectLocked() {
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil

        guard !isStopped, let host = currentHost else { return }
        queue.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self, !self.isStopped, self.currentHost == host else { return }
            self.connectLocked(host: host)
        }
    }
}
