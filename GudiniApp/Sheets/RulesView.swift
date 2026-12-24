import SwiftUI

struct RulesView: View {
    @EnvironmentObject private var vpn: VPNManager
    @Environment(\.dismiss) private var dismiss

    @State private var newType: CustomRule.MatchType = .domainSuffix
    @State private var newValue = ""
    @State private var newAction: CustomRule.Action = .direct

    var body: some View {
        NavigationStack {
            List {
                Section("Режим маршрутизации") {
                    Picker("Режим", selection: Binding(
                        get: { vpn.settings.routingMode },
                        set: { mode in
                            var updated = vpn.settings
                            updated.routingMode = mode
                            vpn.saveSettings(updated)
                        }
                    )) {
                        ForEach(RoutingMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("Новое правило") {
                    Picker("Тип", selection: $newType) {
                        ForEach(CustomRule.MatchType.allCases, id: \.self) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    TextField("example.com или 192.168.1.0/24", text: $newValue)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Действие", selection: $newAction) {
                        ForEach(CustomRule.Action.allCases, id: \.self) { a in
                            Text(a.title).tag(a)
                        }
                    }
                    Button("Добавить правило") {
                        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        var updated = vpn.rules
                        updated.append(CustomRule(matchType: newType, value: trimmed, action: newAction))
                        vpn.saveRules(updated)
                        newValue = ""
                    }
                    .foregroundColor(GudiniTheme.accentLight)
                    .disabled(newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("Пользовательские правила (\(vpn.rules.count))") {
                    if vpn.rules.isEmpty {
                        Text("Правил пока нет")
                            .foregroundColor(GudiniTheme.textMuted)
                    } else {
                        ForEach(vpn.rules) { rule in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rule.value)
                                        .fontWeight(.medium)
                                    Text("\(rule.matchType.title) → \(rule.action.title)")
                                        .font(.caption)
                                        .foregroundColor(GudiniTheme.textMuted)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { rule.enabled },
                                    set: { val in
                                        var updated = vpn.rules
                                        if let idx = updated.firstIndex(where: { $0.id == rule.id }) {
                                            updated[idx].enabled = val
                                            vpn.saveRules(updated)
                                        }
                                    }
                                ))
                                .labelsHidden()
                            }
                        }
                        .onDelete { offsets in
                            var updated = vpn.rules
                            updated.remove(atOffsets: offsets)
                            vpn.saveRules(updated)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GudiniTheme.background)
            .navigationTitle("Правила")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
