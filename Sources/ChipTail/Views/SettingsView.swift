import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let load: Double
    @Bindable private var preferences = Preferences.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredIcon: MenuIcon?

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 8)
                    icons
                    Spacer(minLength: 12)
                    displayOptions
                    Spacer(minLength: 12)
                    VStack(spacing: 8) {
                        LoginItemToggle()
                            .toggleStyle(.switch)
                    }
                    .panelSection()
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: viewport.size.height)
            }
        }
        .font(.system(size: 13))
    }

    private var icons: some View {
        VStack(spacing: 12) {
            HStack {
                Text(L("菜单栏图标", "Menu bar icon")).fontWeight(.semibold)
                Spacer()
                Text(preferences.icon.name).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(MenuIcon.allCases, id: \.self) { icon in
                    iconButton(icon)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("菜单栏图标", "Menu bar icon"))

            if reduceMotion && preferences.icon != .gauge {
                Text(L("已减少动态效果", "Reduce Motion is on"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .panelSection()
    }

    private var displayOptions: some View {
        VStack(spacing: 12) {
            HStack {
                let language = L("语言", "Language")
                Text(language)
                Spacer()
                Picker(language, selection: $preferences.language) {
                    Text(L("跟随系统", "System")).tag(AppLanguage.system)
                    Text("简体中文").tag(AppLanguage.chinese)
                    Text("English").tag(AppLanguage.english)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            Divider()
            Picker(selection: $preferences.appearance) {
                Image(systemName: "circle.lefthalf.filled").accessibilityLabel(L("跟随系统", "System")).tag(PanelAppearance.system)
                Image(systemName: "sun.max").accessibilityLabel(L("浅色", "Light")).tag(PanelAppearance.light)
                Image(systemName: "moon").accessibilityLabel(L("深色", "Dark")).tag(PanelAppearance.dark)
            } label: {
                Text(L("外观", "Appearance")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .pickerStyle(.segmented)
        }
        .panelSection()
    }

    private func iconButton(_ icon: MenuIcon) -> some View {
        let selected = icon == preferences.icon
        return Button {
            preferences.icon = icon
        } label: {
            Group {
                if let frame = icon.stillFrame {
                    if (selected || hoveredIcon == icon) && !reduceMotion {
                        IconPreview(icon: icon, load: load)
                            .frame(width: icon.width, height: 18)
                    } else {
                        Image(decorative: frame, scale: 2).renderingMode(.template)
                    }
                } else {
                    Image(nsImage: StatusIcon.gaugeImage(selected ? load : 40))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Color.orange.opacity(0.14) : .primary.opacity(hoveredIcon == icon ? 0.1 : 0.05),
                        in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 9).stroke(.orange, lineWidth: 1.5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredIcon = icon }
            else if hoveredIcon == icon { hoveredIcon = nil }
        }
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct IconPreview: NSViewRepresentable {
    let icon: MenuIcon
    let load: Double

    func makeNSView(context: Context) -> StatusIcon { StatusIcon(frame: .zero) }

    func updateNSView(_ view: StatusIcon, context: Context) {
        view.update(load: load, icon: icon)
    }
}

private struct LoginItemToggle: View {
    @State private var status: SMAppService.Status = .notRegistered
    @State private var error: String?

    var body: some View {
        Toggle(isOn: Binding(get: { status == .enabled }, set: change)) {
            Text(L("登录时启动", "Launch at login"))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
        if status == .requiresApproval {
            Button(L("在系统设置中允许登录项…", "Allow in System Settings…")) {
                SMAppService.openSystemSettingsLoginItems()
            }
            .buttonStyle(.link)
        }
        if let error {
            Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func refresh() {
        let current = SMAppService.mainApp.status
        if current != status { error = nil }
        status = current
    }

    private func change(_ enabled: Bool) {
        let service = SMAppService.mainApp
        if enabled && status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        do {
            if enabled { try service.register() } else { try service.unregister() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }
}
