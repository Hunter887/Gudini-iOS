import SwiftUI

struct SubscriptionsView: View {
    @EnvironmentObject private var vpn: VPNManager
    @Environment(\.dismiss) private var dismiss

    @State private var subName = ""
    @State private var subURL = ""
    @State private var singleKey = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Добавить подписку") {
                    TextField("Название (например, Основная)", text: $subName)
                    TextField("https://...", text: $subURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button {
                        let name = subName
                        let url = subURL
                        subName = ""
                        subURL = ""
                        Task { await vpn.addSubscription(name: name, url: url) }
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                            Text("Загрузить подписку")
                        }
                        .foregroundColor(GudiniTheme.accentLight)
                    }
                    .disabled(subURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vpn.isUpdatingSubscriptions)
                }

                Section("Импорт одного ключа") {
                    TextField("vless://, vmess://, trojan://, ss://, hy2://, wg://", text: $singleKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        vpn.importKey(singleKey)
                        singleKey = ""
                    } label: {
                        HStack {
                            Image(systemName: "key.fill")
                            Text("Добавить сервер")
                        }
                        .foregroundColor(GudiniTheme.accentLight)
                    }
                    .disabled(singleKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("Мои подписки (\(vpn.subscriptions.count))") {
                    if vpn.subscriptions.isEmpty {
                        Text("Подписок пока нет")
                            .foregroundColor(GudiniTheme.textMuted)
                    } else {
                        ForEach(vpn.subscriptions) { sub in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(sub.name)
                                        .fontWeight(.semibold)
                                    Spacer()
                                    Text("\(sub.serverCount) серв.")
                                        .font(.caption)
                                        .foregroundColor(GudiniTheme.accentLight)
                                }
                                Text(sub.url)
                                    .font(.caption)
                                    .foregroundColor(GudiniTheme.textMuted)
                                    .lineLimit(1)
                                HStack {
                                    Button("Обновить") {
                                        Task { await vpn.updateSubscription(sub) }
                                    }
                                    .font(.caption)
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    Button("Удалить", role: .destructive) {
                                        vpn.deleteSubscription(sub)
                                    }
                                    .font(.caption)
                                    .buttonStyle(.borderless)
                                }
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GudiniTheme.background)
            .navigationTitle("Подписки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
