import Foundation
import Network
import Combine
#if !GUDINI_UI_ONLY
import NetworkExtension
#endif

enum ConnectionPhase: Equatable {
    case disconnected
    case connecting
    case connected
    case disconnecting
    case error(String)

    var title: String {
        switch self {
        case .disconnected: return "Отключено"
        case .connecting: return "Подключение..."
        case .connected: return "Подключено"
        case .disconnecting: return "Отключение..."
        case .error: return "Ошибка"
        }
    }

    var isActive: Bool {
        self == .connected || self == .connecting
    }
}

@MainActor
final class VPNManager: ObservableObject {
    @Published var servers: [ServerNode] = []
    @Published var selectedServerID: UUID?
    @Published var subscriptions: [Subscription] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var rules: [CustomRule] = []
    @Published var phase: ConnectionPhase = .disconnected
    @Published var connectedSince: Date?
    @Published var logs: [TunnelLogEntry] = []
    @Published var isPinging: Bool = false
    @Published var isUpdatingSubscriptions: Bool = false
    @Published var bannerError: String?

    #if !GUDINI_UI_ONLY
    private var manager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?
    #endif
    private let store = SharedStore.shared

    var selectedServer: ServerNode? {
        servers.first(where: { $0.id == selectedServerID }) ?? servers.first
    }

    init() {
        loadFromStore()
        #if !GUDINI_UI_ONLY
        observeTunnelStatus()
        Task {
            await loadOrCreateManager()
        }
        #endif
    }

    deinit {
        #if !GUDINI_UI_ONLY
        if let observer = statusObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        #endif
    }

    // MARK: - Persistence

    func loadFromStore() {
        servers = store.loadServers()
        selectedServerID = store.loadSelectedServerID() ?? servers.first?.id
        subscriptions = store.loadSubscriptions()
        settings = store.loadSettings()
        rules = store.loadRules()
        logs = store.loadLogs()
    }

    func saveSettings(_ newSettings: AppSettings) {
        settings = newSettings
        store.saveSettings(newSettings)
        log("Настройки сохранены (DNS: \(newSettings.dnsResolver.title))")
    }

    func saveRules(_ newRules: [CustomRule]) {
        rules = newRules
        store.saveRules(newRules)
        log("Правила маршрутизации обновлены (\(newRules.count))")
    }

    func selectServer(_ server: ServerNode) {
        selectedServerID = server.id
        store.saveSelectedServerID(server.id)
    }

    func log(_ message: String, level: String = "INFO") {
        store.appendLog(message, level: level)
        logs = store.loadLogs()
    }

    func refreshLogs() {
        logs = store.loadLogs()
    }

    func clearLogs() {
        store.clearLogs()
        logs = []
    }

    // MARK: - Import & Subscriptions

    func importKey(_ rawURI: String) {
        do {
            let node = try URIParser.parseNode(rawURI)
            servers.append(node)
            store.saveServers(servers)
            if selectedServerID == nil {
                selectServer(node)
            }
            bannerError = nil
            log("Добавлен сервер: \(node.name) (\(node.proto.displayName))")
        } catch {
            bannerError = error.localizedDescription
            log("Ошибка импорта: \(error.localizedDescription)", level: "ERROR")
        }
    }

    func deleteServer(_ server: ServerNode) {
        servers.removeAll { $0.id == server.id }
        store.saveServers(servers)
        if selectedServerID == server.id {
            selectedServerID = servers.first?.id
            store.saveSelectedServerID(selectedServerID)
        }
    }

    func addSubscription(name: String, url: String) async {
        let sub = Subscription(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Подписка" : name,
            url: url.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        subscriptions.append(sub)
        store.saveSubscriptions(subscriptions)
        await updateSubscription(sub)
    }

    func updateSubscription(_ sub: Subscription) async {
        isUpdatingSubscriptions = true
        defer { isUpdatingSubscriptions = false }
        do {
            let result = try await SubscriptionService.fetch(
                urlString: sub.url,
                subscriptionID: sub.id,
                sendHWID: settings.sendHWID
            )
            servers.removeAll { $0.subscriptionID == sub.id }
            servers.append(contentsOf: result.nodes)
            store.saveServers(servers)

            if selectedServerID == nil || !servers.contains(where: { $0.id == selectedServerID }) {
                selectServer(result.nodes[0])
            }

            if let idx = subscriptions.firstIndex(where: { $0.id == sub.id }) {
                subscriptions[idx].lastUpdated = Date()
                subscriptions[idx].serverCount = result.nodes.count
                store.saveSubscriptions(subscriptions)
            }

            bannerError = nil
            let skipNote = result.skippedCount > 0 ? ", пропущено: \(result.skippedCount)" : ""
            log("Подписка «\(sub.name)» обновлена: \(result.nodes.count) серв.\(skipNote)")
        } catch {
            bannerError = error.localizedDescription
            log("Ошибка подписки «\(sub.name)»: \(error.localizedDescription)", level: "ERROR")
        }
    }

    func updateAllSubscriptions() async {
        for sub in subscriptions {
            await updateSubscription(sub)
        }
    }

    func deleteSubscription(_ sub: Subscription) {
        subscriptions.removeAll { $0.id == sub.id }
        servers.removeAll { $0.subscriptionID == sub.id }
        store.saveSubscriptions(subscriptions)
        store.saveServers(servers)
        if !servers.contains(where: { $0.id == selectedServerID }) {
            selectedServerID = servers.first?.id
            store.saveSelectedServerID(selectedServerID)
        }
    }

    // MARK: - Ping

    func pingAllServers() async {
        guard !servers.isEmpty, !isPinging else { return }
        isPinging = true
        defer { isPinging = false }

        let targets = servers
        await withTaskGroup(of: (UUID, Int?).self) { group in
            for node in targets {
                group.addTask {
                    let latency = await Self.tcpPing(host: node.host, port: node.port)
                    return (node.id, latency)
                }
            }
            for await (id, latency) in group {
                if let idx = servers.firstIndex(where: { $0.id == id }) {
                    servers[idx].pingMs = latency
                }
            }
        }
        store.saveServers(servers)
        log("Пинг обновлён для \(targets.count) серверов")
    }

    private nonisolated static func tcpPing(host: String, port: Int, timeout: TimeInterval = 3.0) async -> Int? {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else { return nil }
        return await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "com.gudini.vpn.ping.\(host).\(port)")
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            let start = Date()
            var finished = false

            let finish: (Int?) -> Void = { value in
                guard !finished else { return }
                finished = true
                connection.cancel()
                continuation.resume(returning: value)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let ms = Int(Date().timeIntervalSince(start) * 1000)
                    finish(max(1, ms))
                case .failed, .cancelled:
                    finish(nil)
                default:
                    break
                }
            }

            queue.asyncAfter(deadline: .now() + timeout) {
                finish(nil)
            }
            connection.start(queue: queue)
        }
    }

    // MARK: - NetworkExtension Lifecycle

    func toggleConnection() {
        switch phase {
        case .connected, .connecting:
            disconnect()
        default:
            Task { await connect() }
        }
    }

    func connect() async {
        guard let server = selectedServer else {
            bannerError = "Сначала добавьте сервер или подписку."
            return
        }

        do {
            let configJSON = try SingBoxConfigBuilder.buildConfigJSON(
                server: server,
                settings: settings,
                rules: rules
            )
            store.saveActiveConfigJSON(configJSON)
            log("Запуск туннеля: \(server.name) (\(server.subtitle))")
        } catch {
            bannerError = error.localizedDescription
            phase = .error(error.localizedDescription)
            log("Ошибка конфигурации: \(error.localizedDescription)", level: "ERROR")
            return
        }

        #if GUDINI_UI_ONLY
        let msg = "UI-сборка для теста (без NetworkExtension). Сам VPN-туннель работает только с платной подписью Apple Developer и Libbox."
        bannerError = msg
        phase = .disconnected
        log(msg, level: "WARN")
        return
        #else
        await loadOrCreateManager()
        guard let manager else {
            let msg = "Не удалось инициализировать VPN-профиль (нужна подпись NetworkExtension)."
            bannerError = msg
            phase = .error(msg)
            log(msg, level: "ERROR")
            return
        }

        do {
            manager.isEnabled = true
            manager.isOnDemandEnabled = settings.autoConnectOnDemand
            if settings.killSwitch {
                manager.protocolConfiguration?.includeAllNetworks = true
                manager.protocolConfiguration?.excludeLocalNetworks = settings.bypassLAN
            } else {
                manager.protocolConfiguration?.includeAllNetworks = false
            }
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()

            phase = .connecting
            try manager.connection.startVPNTunnel()
        } catch {
            bannerError = error.localizedDescription
            phase = .error(error.localizedDescription)
            log("Ошибка старта VPN: \(error.localizedDescription)", level: "ERROR")
        }
        #endif
    }

    func disconnect() {
        #if !GUDINI_UI_ONLY
        manager?.connection.stopVPNTunnel()
        #endif
        phase = .disconnecting
        connectedSince = nil
        log("Отключение туннеля")
        #if GUDINI_UI_ONLY
        phase = .disconnected
        #endif
    }

    #if !GUDINI_UI_ONLY
    private func loadOrCreateManager() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if let existing = managers.first {
                self.manager = existing
            } else {
                let newManager = NETunnelProviderManager()
                let proto = NETunnelProviderProtocol()
                proto.providerBundleIdentifier = TunnelConstants.tunnelBundleID
                proto.serverAddress = "Gudini VPN"
                newManager.protocolConfiguration = proto
                newManager.localizedDescription = TunnelConstants.tunnelLocalizedDescription
                newManager.isEnabled = true
                self.manager = newManager
            }
            if let status = self.manager?.connection.status {
                apply(status: status)
            }
        } catch {
            log("NETunnelProviderManager недоступен: \(error.localizedDescription)", level: "WARN")
        }
    }

    private func observeTunnelStatus() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let connection = notification.object as? NEVPNConnection else { return }
            Task { @MainActor in
                self?.apply(status: connection.status)
            }
        }
    }

    private func apply(status: NEVPNStatus) {
        switch status {
        case .connected:
            phase = .connected
            if connectedSince == nil { connectedSince = Date() }
        case .connecting, .reasserting:
            phase = .connecting
        case .disconnecting:
            phase = .disconnecting
        case .disconnected, .invalid:
            phase = .disconnected
            connectedSince = nil
        @unknown default:
            phase = .disconnected
        }
    }
    #endif
}
