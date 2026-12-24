import SwiftUI

struct LogsView: View {
    @EnvironmentObject private var vpn: VPNManager
    @Environment(\.dismiss) private var dismiss

    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        NavigationStack {
            Group {
                if vpn.logs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 32))
                            .foregroundColor(GudiniTheme.textMuted)
                        Text("Журнал пуст")
                            .foregroundColor(GudiniTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(vpn.logs.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(entry.level)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(levelColor(entry.level))
                                Text(formatter.string(from: entry.timestamp))
                                    .font(.system(size: 11).monospacedDigit())
                                    .foregroundColor(GudiniTheme.textMuted)
                            }
                            Text(entry.message)
                                .font(.system(size: 13))
                                .foregroundColor(GudiniTheme.textPrimary)
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(GudiniTheme.background)
            .navigationTitle("Журнал")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Очистить", role: .destructive) {
                        vpn.clearLogs()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button {
                            vpn.refreshLogs()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        Button("Готово") { dismiss() }
                    }
                }
            }
            .onAppear {
                vpn.refreshLogs()
            }
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.uppercased() {
        case "ERROR": return GudiniTheme.danger
        case "WARN": return .orange
        default: return GudiniTheme.accentLight
        }
    }
}
