import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vpn: VPNManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Сеть и DNS") {
                    Picker("DNS-резолвер", selection: binding(\.dnsResolver)) {
                        ForEach(DNSResolver.allCases) { resolver in
                            Text(resolver.title).tag(resolver)
                        }
                    }
                    Toggle("Обход локальной сети (LAN)", isOn: binding(\.bypassLAN))
                    Toggle("Kill Switch (strict route)", isOn: binding(\.killSwitch))
                    Toggle("Автоподключение (On Demand)", isOn: binding(\.autoConnectOnDemand))
                }

                Section("Подписки") {
                    Toggle("Передавать HWID при обновлении", isOn: binding(\.sendHWID))
                }

                Section("О приложении") {
                    LabeledContent("Версия", value: "1.8.3 (iOS)")
                    LabeledContent("Ядро туннеля", value: "sing-box (Libbox)")
                    LabeledContent("App Group", value: TunnelConstants.appGroupID)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GudiniTheme.background)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { vpn.settings[keyPath: keyPath] },
            set: { value in
                var copy = vpn.settings
                copy[keyPath: keyPath] = value
                vpn.saveSettings(copy)
            }
        )
    }
}
