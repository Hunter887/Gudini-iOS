import Foundation

public final class SharedStore {
    public static let shared = SharedStore()

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let servers = "gudini.servers"
        static let selectedServerID = "gudini.selectedServerID"
        static let subscriptions = "gudini.subscriptions"
        static let settings = "gudini.settings"
        static let rules = "gudini.rules"
        static let activeConfig = "gudini.activeConfigJSON"
        static let logs = "gudini.logs"
        static let deviceID = "gudini.deviceID"
    }

    private init() {
        self.defaults = UserDefaults(suiteName: TunnelConstants.appGroupID) ?? .standard
    }

    // MARK: - Servers

    public func loadServers() -> [ServerNode] {
        guard let data = defaults.data(forKey: Keys.servers),
              let items = try? decoder.decode([ServerNode].self, from: data) else {
            return []
        }
        return items
    }

    public func saveServers(_ servers: [ServerNode]) {
        if let data = try? encoder.encode(servers) {
            defaults.set(data, forKey: Keys.servers)
        }
    }

    public func loadSelectedServerID() -> UUID? {
        guard let str = defaults.string(forKey: Keys.selectedServerID) else { return nil }
        return UUID(uuidString: str)
    }

    public func saveSelectedServerID(_ id: UUID?) {
        defaults.set(id?.uuidString, forKey: Keys.selectedServerID)
    }

    // MARK: - Subscriptions

    public func loadSubscriptions() -> [Subscription] {
        guard let data = defaults.data(forKey: Keys.subscriptions),
              let items = try? decoder.decode([Subscription].self, from: data) else {
            return []
        }
        return items
    }

    public func saveSubscriptions(_ subscriptions: [Subscription]) {
        if let data = try? encoder.encode(subscriptions) {
            defaults.set(data, forKey: Keys.subscriptions)
        }
    }

    // MARK: - Settings & Rules

    public func loadSettings() -> AppSettings {
        guard let data = defaults.data(forKey: Keys.settings),
              let settings = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public func saveSettings(_ settings: AppSettings) {
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: Keys.settings)
        }
    }

    public func loadRules() -> [CustomRule] {
        guard let data = defaults.data(forKey: Keys.rules),
              let rules = try? decoder.decode([CustomRule].self, from: data) else {
            return []
        }
        return rules
    }

    public func saveRules(_ rules: [CustomRule]) {
        if let data = try? encoder.encode(rules) {
            defaults.set(data, forKey: Keys.rules)
        }
    }

    // MARK: - Active Tunnel Config

    public func saveActiveConfigJSON(_ json: String) {
        defaults.set(json, forKey: Keys.activeConfig)
    }

    public func loadActiveConfigJSON() -> String? {
        defaults.string(forKey: Keys.activeConfig)
    }

    // MARK: - HWID

    public func deviceHWID() -> String {
        if let existing = defaults.string(forKey: Keys.deviceID), !existing.isEmpty {
            return existing
        }
        let generated = "gudini-ios-" + UUID().uuidString.lowercased()
        defaults.set(generated, forKey: Keys.deviceID)
        return generated
    }

    // MARK: - Ring-buffered Logs

    public func appendLog(_ message: String, level: String = "INFO") {
        var entries = loadLogs()
        entries.append(TunnelLogEntry(level: level, message: message))
        if entries.count > TunnelConstants.maxLogLines {
            entries.removeFirst(entries.count - TunnelConstants.maxLogLines)
        }
        if let data = try? encoder.encode(entries) {
            defaults.set(data, forKey: Keys.logs)
        }
    }

    public func loadLogs() -> [TunnelLogEntry] {
        guard let data = defaults.data(forKey: Keys.logs),
              let entries = try? decoder.decode([TunnelLogEntry].self, from: data) else {
            return []
        }
        return entries
    }

    public func clearLogs() {
        defaults.removeObject(forKey: Keys.logs)
    }
}
