import SwiftUI

enum VezdeLayout {
    static let width: CGFloat = 466
    static let contentHeight: CGFloat = 570
    static let ink = Color(red: 0.95, green: 0.97, blue: 0.96)
    static let muted = Color(red: 0.66, green: 0.71, blue: 0.70)
    static let mint = Color(red: 0.52, green: 0.98, blue: 0.73)

    static func background(connected: Bool) -> Color {
        connected ? Color(red: 0.047, green: 0.073, blue: 0.068) : Color(white: 0.072)
    }

    static func panel(connected: Bool) -> Color {
        connected ? Color(red: 0.069, green: 0.118, blue: 0.106) : Color(white: 0.103)
    }
}

enum VezdeTab: String, CaseIterable {
    case home = "Главная"
    case profile = "Профиль"
    case settings = "Настройки"

    var symbol: String {
        switch self {
        case .home: return "house"
        case .profile: return "person.crop.circle"
        case .settings: return "gearshape"
        }
    }
}

struct VezdeNavigationBar: View {
    @ObservedObject var preferences: AppPreferences
    let current: VezdeTab
    let connected: Bool
    var navigate: (VezdeTab) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(VezdeTab.allCases, id: \.self) { tab in
                let selected = tab == current
                Button { navigate(tab) } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 18, weight: selected ? .semibold : .medium))
                        Text(preferences.text(tab.rawValue))
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(selected ? (connected ? VezdeLayout.mint : VezdeLayout.ink) : VezdeLayout.muted)
                    .background(.white.opacity(selected ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(VezdePress())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(7)
        .background(VezdeLayout.panel(connected: connected), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.08)))
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }
}

struct VezdeAccountView: View {
    @ObservedObject var model: VPNModel
    @ObservedObject var preferences: AppPreferences
    @State private var activationCode = ""
    @State private var subscriptionLink = ""
    @State private var activationMethod: VoxActivationMethod = .code
    @State private var activationError: String?
    @State private var showingDevices = false
    @FocusState private var activationFieldFocused: Bool

    private var connected: Bool { model.state == .connected }
    private var panel: Color { VezdeLayout.panel(connected: connected) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(preferences.text("Профиль"))
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .tracking(-0.9)
                Spacer()
                if model.voxActivated {
                    Button { model.refreshVoxUsage() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 36, height: 36)
                            .background(panel, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(VezdePress())
                    .accessibilityLabel(preferences.text("Обновить данные подписки"))
                    .help(preferences.text("Обновить данные подписки"))
                }
            }
            if model.voxActivated {
                identity
                subscription
                usageSummary(model.voxUsage)
                if model.voxUsageUnavailable {
                    Text(preferences.text("Данные подписки недоступны. Обновить."))
                        .font(.system(size: 12))
                        .foregroundStyle(VezdeLayout.muted)
                }
                Button(preferences.text("Выйти из подписки"), action: model.clearVoxAccess)
                    .buttonStyle(.link)
                    .disabled(!model.isIdle || model.voxBusy)
            } else {
                activation
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(VezdeLayout.ink)
        .onAppear { if model.voxActivated { model.refreshVoxUsage() } }
        .onDisappear { clearActivationForm() }
        .sheet(isPresented: $showingDevices) {
            VezdeDeviceSheet(model: model, preferences: preferences)
        }
    }

    private var identity: some View {
        HStack(spacing: 13) {
            Image(systemName: "envelope")
                .font(.system(size: 19, weight: .medium))
                .frame(width: 45, height: 45)
                .foregroundStyle(connected ? VezdeLayout.mint : VezdeLayout.ink)
                .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(preferences.text("Логин (почта)"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(VezdeLayout.muted)
                Text(model.voxUsage?.email ?? preferences.text("Почта не указана"))
                    .font(.system(size: 17, weight: .semibold))
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 15))
    }

    private var subscription: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(preferences.text(model.voxUsage?.demo == true ? "Демо-подписка" : "Подписка Vezde"))
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                Spacer(minLength: 4)
                if let status = subscriptionStatus {
                    Text(preferences.text(status))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(model.voxUsage?.subscriptionStatus == "active" ? VezdeLayout.mint : VezdeLayout.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.07), in: Capsule())
                }
            }
            Divider().overlay(.white.opacity(0.06))
            HStack(spacing: 8) {
                Label(preferences.text(model.voxUsage?.expiresAt == nil ? "Срок доступа" : "Действует до"),
                      systemImage: "calendar")
                    .foregroundStyle(VezdeLayout.muted)
                Spacer(minLength: 5)
                Text(expirationLabel)
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.system(size: 13))
            VStack(alignment: .leading, spacing: 5) {
                Button {} label: {
                    Label(preferences.text("Продлить подписку"), systemImage: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(VezdePress())
                .disabled(true)
                Text(preferences.text("Оплата пока недоступна"))
                    .font(.system(size: 11))
                    .foregroundStyle(VezdeLayout.muted)
            }
        }
        .padding(15)
        .background(panel, in: RoundedRectangle(cornerRadius: 15))
    }

    private func usageSummary(_ usage: VoxUsage?) -> some View {
        VStack(spacing: 9) {
            Button { showingDevices = true } label: {
                HStack(spacing: 9) {
                    usageRow("Устройства", icon: "laptopcomputer.and.iphone",
                             value: usage.map { "\($0.devicesUsed) / \($0.deviceLimit)" } ?? "—")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(VezdeLayout.muted)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(VezdePress())
            .help(preferences.text("Показать список устройств"))
            if let usage {
                Divider()
                usageRow("Трафик за месяц", icon: "arrow.up.arrow.down",
                         value: ByteCountFormatter.string(fromByteCount: usage.monthlyBytes, countStyle: .decimal))
                if usage.trafficUnlimited == true {
                    Divider()
                    usageRow("Лимит трафика", icon: "infinity", value: preferences.text("Безлимит"))
                } else if let limit = usage.trafficLimitGB {
                    Divider()
                    let locale = Locale(identifier: preferences.language.rawValue)
                    usageRow("Лимит трафика", icon: "gauge.with.dots.needle.33percent",
                             value: limit.formatted(.number.locale(locale)) + " " + preferences.text("ГБ"))
                }
            }
        }
        .padding(13)
        .background(panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private func usageRow(_ title: String, icon: String, value: String) -> some View {
        HStack {
            Label(preferences.text(title), systemImage: icon)
                .foregroundStyle(VezdeLayout.muted)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .font(.system(size: 13))
        .accessibilityElement(children: .combine)
    }

    private var activation: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                Image(systemName: "key.horizontal")
                    .font(.system(size: 21, weight: .medium))
                    .frame(width: 46, height: 46)
                    .foregroundStyle(VezdeLayout.mint)
                    .background(VezdeLayout.mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
                Text(preferences.text("Активировать подписку"))
                    .font(.system(size: 23, weight: .bold, design: .rounded))
                    .tracking(-0.55)
            }
            HStack(spacing: 5) {
                ForEach(VoxActivationMethod.allCases, id: \.self) { method in
                    activationTab(method)
                }
            }
            .padding(4)
            .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 12))
            .disabled(model.voxBusy)

            VStack(alignment: .leading, spacing: 8) {
                Text(preferences.text(activationMethod == .code ? "Код активации" : "Ссылка подписки"))
                    .font(.system(size: 13, weight: .semibold))
                HStack(spacing: 8) {
                    SecureField(
                        "",
                        text: activationInput,
                        prompt: Text(activationMethod == .code ? "qv_…" : "https://…")
                            .foregroundColor(VezdeLayout.muted)
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .accessibilityLabel(preferences.text(activationMethod == .code ? "Код активации" : "Ссылка подписки"))
                    .focused($activationFieldFocused)
                    Button(action: pasteActivation) {
                        Image(systemName: "clipboard")
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(VezdePress())
                    .help(preferences.text("Вставить"))
                    .accessibilityLabel(preferences.text("Вставить"))
                }
                .padding(.leading, 11)
                .padding(6)
                .background(.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 11))
                .overlay {
                    RoundedRectangle(cornerRadius: 11).strokeBorder(
                        activationFieldFocused ? VezdeLayout.mint.opacity(0.55) : .white.opacity(0.12)
                    )
                }
                .disabled(model.voxBusy)
                Text(preferences.text(activationMethod == .code
                                      ? "Введите код, который получили при покупке подписки."
                                      : "Подойдёт та же ссылка Vezde, что и для Happ."))
                    .font(.system(size: 12))
                    .foregroundStyle(VezdeLayout.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let activationError {
                    Label(preferences.text(activationError), systemImage: "exclamationmark.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 1, green: 0.65, blue: 0.59))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(action: submitActivation) {
                HStack(spacing: 8) {
                    if model.voxBusy { ProgressView().controlSize(.small).accessibilityHidden(true) }
                    Text(preferences.text(model.voxBusy ? "Проверяем подписку…" : "Активировать"))
                        .font(.system(size: 14, weight: .bold))
                    if !model.voxBusy {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Color(white: 0.07))
                .background(VezdeLayout.mint, in: RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(VezdePress(dimWhenDisabled: !model.voxBusy))
            .keyboardShortcut(.defaultAction)
            .disabled(!model.voxAvailable || !model.isIdle || model.voxBusy
                      || activationInput.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color(red: 0.095, green: 0.135, blue: 0.12), panel],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ), in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.09)) }
        .onChange(of: activationInput.wrappedValue) { _ in activationError = nil }
    }

    private var activationInput: Binding<String> {
        activationMethod == .code ? $activationCode : $subscriptionLink
    }

    private func activationTab(_ method: VoxActivationMethod) -> some View {
        let selected = activationMethod == method
        return Button {
            activationMethod = method
            activationError = nil
            activationFieldFocused = true
        } label: {
            Label(preferences.text(method == .code ? "По коду" : "По ссылке"),
                  systemImage: method == .code ? "number" : "link")
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 35)
                .foregroundStyle(selected ? VezdeLayout.mint : VezdeLayout.muted)
                .background(selected ? VezdeLayout.mint.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }
        .buttonStyle(VezdePress())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func pasteActivation() {
        guard let value = NSPasteboard.general.string(forType: .string),
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            activationError = "В буфере обмена нет текста."
            return
        }
        if VoxActivationMethod.link.credential(from: value) != nil {
            activationMethod = .link
        } else if VoxActivationMethod.code.credential(from: value) != nil {
            activationMethod = .code
        }
        activationInput.wrappedValue = value
        activationError = nil
        activationFieldFocused = true
    }

    private func submitActivation() {
        activationError = nil
        model.activateVox(activationInput.wrappedValue, method: activationMethod,
                          onFailure: { activationError = $0 }, onSuccess: clearActivationForm)
    }

    private func clearActivationForm() {
        activationCode = ""
        subscriptionLink = ""
        activationError = nil
    }

    private var subscriptionStatus: String? {
        switch model.voxUsage?.subscriptionStatus {
        case "active": return "Активна"
        case "suspended": return "Приостановлена"
        case "pending": return "Ожидает подключения"
        case "expired": return "Срок истёк"
        default: return nil
        }
    }

    private var expirationLabel: String {
        guard let usage = model.voxUsage else { return "—" }
        guard let timestamp = usage.expiresAt else { return preferences.text("Без даты окончания") }
        guard let date = ISO8601DateFormatter().date(from: timestamp) else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: preferences.language.rawValue)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

private struct VezdeDeviceSheet: View {
    @ObservedObject var model: VPNModel
    @ObservedObject var preferences: AppPreferences
    @Environment(\.dismiss) private var dismiss
    @State private var list: VoxDeviceList?
    @State private var error: String?
    @State private var loading = false
    @State private var resetting = false
    @State private var resetCandidate: VoxRegisteredDevice?
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(preferences.text("Устройства"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Spacer()
                Button { Task { await reload() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(VezdePress())
                .help(preferences.text("Обновить список устройств"))
                .accessibilityLabel(preferences.text("Обновить список устройств"))
                .disabled(loading || resetting)
            }
            if let list {
                if list.devices.isEmpty {
                    Text(preferences.text("Устройств пока нет."))
                        .foregroundStyle(VezdeLayout.muted)
                } else {
                    ScrollView {
                        VStack(spacing: 7) {
                            ForEach(list.devices) { device in
                                deviceRow(device, canReset: list.canReset)
                            }
                        }
                    }
                    .frame(height: min(290, CGFloat(list.devices.count) * 72))
                }
                if !list.canReset, !list.devices.isEmpty {
                    Text(preferences.text("Для сброса устройств войдите по коду активации."))
                        .font(.system(size: 12))
                        .foregroundStyle(VezdeLayout.muted)
                }
            }
            if let error {
                Label(preferences.text(error), systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }
            HStack {
                if loading || resetting { ProgressView().controlSize(.small) }
                Spacer()
                Button { dismiss() } label: {
                    Text(preferences.text("Готово"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(white: 0.08))
                        .padding(.horizontal, 15)
                        .frame(height: 32)
                        .background(VezdeLayout.mint, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(VezdePress())
                .keyboardShortcut(.defaultAction)
                .disabled(resetting)
            }
        }
        .padding(20)
        .frame(width: 410)
        .foregroundStyle(VezdeLayout.ink)
        .background(VezdeLayout.panel(connected: false))
        .tint(VezdeLayout.mint)
        .interactiveDismissDisabled(resetting)
        .task { await reload() }
        .confirmationDialog(preferences.text("Сбросить слот устройства?"), isPresented: $confirmingReset,
                            titleVisibility: .visible, presenting: resetCandidate) { device in
            Button(preferences.text("Сбросить слот"), role: .destructive) {
                Task { await reset(device) }
            }
            Button(preferences.text("Отмена"), role: .cancel) {}
        } message: { device in
            Text(preferences.text(device.shared
                                  ? "Старые ключи перестанут работать у всех устройств на этой ссылке Happ."
                                  : "Старые ключи этого слота перестанут работать."))
        }
    }

    private func deviceRow(_ device: VoxRegisteredDevice, canReset: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 11) {
                Circle()
                    .fill(device.online ? VezdeLayout.mint : Color.secondary)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(format: preferences.text("Слот %d"), device.slot))
                        .font(.system(size: 14, weight: .semibold))
                    Text(preferences.text(device.online ? "В сети" : "Не в сети"))
                        .font(.system(size: 11))
                        .foregroundStyle(VezdeLayout.muted)
                }
                Spacer()
                if device.current || device.shared {
                    Text(preferences.text(device.current ? "Этот Mac" : "Общий слот Happ"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(VezdeLayout.muted)
                }
                if canReset {
                    Button(preferences.text("Сбросить")) {
                        resetCandidate = device
                        confirmingReset = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(loading || resetting)
                }
            }
            if !device.online, let seen = lastConnection(device.lastSeenAt) {
                Text(seen)
                    .font(.system(size: 11))
                    .foregroundStyle(VezdeLayout.muted)
                    .padding(.leading, 18)
            }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }

    private func lastConnection(_ timestamp: String?) -> String? {
        guard let timestamp else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions.insert(.withFractionalSeconds)
        var date = iso.date(from: timestamp)
        if date == nil {
            iso.formatOptions.remove(.withFractionalSeconds)
            date = iso.date(from: timestamp)
        }
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: preferences.language.rawValue)
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return String(format: preferences.text("Последнее подключение %@"), formatter.string(from: date))
    }

    @MainActor
    private func reload() async {
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            list = try await model.voxDevices()
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    @MainActor
    private func reset(_ device: VoxRegisteredDevice) async {
        guard !resetting else { return }
        resetting = true
        error = nil
        defer { resetting = false }
        do {
            try await model.resetVoxDevice(device.slot)
            await reload()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
