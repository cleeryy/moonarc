//
//  RootView.swift
//  MoonArc for macOS
//
//  Main window: standard macOS sidebar + library/apps detail with native
//  toolbar, search, sheets, toasts and deep links.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension Notification.Name {
    static let moonArcAddHost = Notification.Name("MoonArcAddHost")
    static let moonArcRefresh = Notification.Name("MoonArcRefresh")
    static let moonArcNavigate = Notification.Name("MoonArcNavigate")
    static let moonArcOpenStream = Notification.Name("MoonArcOpenStream")
    static let moonArcDemoStream = Notification.Name("MoonArcDemoStream")
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @Environment(\.moonIsSnapshot) private var snapshot

    private var theme: MoonTheme {
        MoonTheme(settings: model.settings, colorScheme: colorScheme, reduceMotion: reduceMotion)
    }

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .environment(\.moonTheme, theme)
        } detail: {
            DetailColumn()
                .environment(\.moonTheme, theme)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(theme.accent)
        .environment(\.moonTheme, theme)
        .environment(\.moonStrings, model.strings)
        .preferredColorScheme(snapshot ? nil : model.settings.appearance.colorScheme)
        .frame(minWidth: 900, minHeight: 600)
        .sheet(item: $model.activeSheet) { route in
            sheetContent(route)
                .environmentObject(model)
                .environment(\.moonTheme, theme)
                .environment(\.moonStrings, model.strings)
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.9), value: model.toast)
        .confirmationDialog(
            model.hostPendingRemoval.flatMap { model.host($0) }.map { model.strings.f("hosts.remove.confirm", $0.displayName) } ?? "",
            isPresented: Binding(get: { model.hostPendingRemoval != nil }, set: { if !$0 { model.hostPendingRemoval = nil } }),
            titleVisibility: .visible
        ) {
            Button(model.strings.t("hosts.remove"), role: .destructive) {
                if let id = model.hostPendingRemoval {
                    model.removeHost(id)
                }
                model.hostPendingRemoval = nil
            }
            Button(model.strings.t("common.cancel"), role: .cancel) {
                model.hostPendingRemoval = nil
            }
        }
        .onExitCommand { handleEscape() }
        .onReceive(NotificationCenter.default.publisher(for: .moonArcAddHost)) { _ in
            model.activeSheet = .addHost
        }
        .onReceive(NotificationCenter.default.publisher(for: .moonArcRefresh)) { _ in
            model.refreshAll()
        }
        .onReceive(NotificationCenter.default.publisher(for: .moonArcNavigate)) { note in
            if let raw = note.object as? String, let section = SidebarSection(rawValue: raw) {
                model.sidebar = section
                model.path = []
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .moonArcOpenStream)) { _ in
            if model.activeStream != nil {
                openWindow(id: StreamWindowID.id)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .moonArcDemoStream)) { _ in
            let host = model.defaultHost
            model.launchDemoStream(hostName: host?.displayName ?? "MoonArc",
                                   appName: "Moonrise Meadow",
                                   hostID: host?.id)
            openWindow(id: StreamWindowID.id)
        }
        .onOpenURL { url in
            model.handleIncomingURL(url)
        }
        .onDrop(of: [.fileURL, .text, .url], isTargeted: nil) { providers in
            model.handleDrop(providers: providers)
        }
    }

    @ViewBuilder
    private func sheetContent(_ route: SheetRoute) -> some View {
        switch route {
        case .addHost:
            AddHostSheet()
        case .pairing:
            PairingSheet()
        case .customize(let id):
            if let host = model.host(id) {
                CustomizeHostSheet(host: host)
            } else {
                EmptyView()
            }
        case .hostInfo(let id):
            if let host = model.host(id) {
                HostInfoSheet(host: host)
            } else {
                EmptyView()
            }
        }
    }

    private func handleEscape() {
        if !model.searchText.isEmpty {
            model.searchText = ""
        } else if !model.path.isEmpty {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                model.path.removeLast()
            }
        }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.moonIsSnapshot) private var snapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveringSettings = false

    var body: some View {
        ZStack {
            if snapshot {
                (theme.isDark ? Color(hex: 0x232325) : Color(hex: 0xE6E6E8)).ignoresSafeArea()
            } else {
                VisualEffectView(material: .sidebar, blending: .behindWindow).ignoresSafeArea()
            }

            VStack(alignment: .leading, spacing: 0) {
                brandHeader
                    .padding(.horizontal, 16)
                    .padding(.top, snapshot ? 40 : 14)
                    .padding(.bottom, 16)

                Text(model.strings.t("sidebar.library"))
                    .font(.system(size: 11, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 5)

                VStack(spacing: 2) {
                    ForEach(SidebarSection.allCases) { section in
                        Button {
                            select(section)
                        } label: {
                            SidebarRow(section: section,
                                       count: count(for: section),
                                       selected: model.sidebar == section)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(model.sidebar == section ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 10)

                Spacer(minLength: 0)

                footer
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 216, max: 260)
    }

    private func select(_ section: SidebarSection) {
        if reduceMotion {
            model.sidebar = section
            model.path = []
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                model.sidebar = section
                model.path = []
            }
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 9) {
            BrandMark(size: 26)
            Text(model.strings.t("app.name"))
                .font(.system(size: 15, weight: .bold, design: theme.typography.design))
                .foregroundStyle(theme.label)
            Spacer(minLength: 0)
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.separator).frame(height: 1).padding(.horizontal, 14)
            SettingsLink {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.secondaryLabel)
                        .frame(width: 18)
                    Text(model.strings.t("sidebar.settings"))
                        .font(.system(size: 13, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Spacer()
                    Text("⌘,")
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(theme.secondaryLabel)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hoveringSettings ? theme.fill : Color.clear))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hoveringSettings = $0 }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }

    private func count(for section: SidebarSection) -> Int {
        switch section {
        case .hosts: return model.hosts.count
        case .favorites: return model.hosts.filter { $0.favorite }.count
        case .recents: return model.hosts.filter { $0.lastConnected != nil }.count
        }
    }
}

struct SidebarRow: View {
    let section: SidebarSection
    let count: Int
    let selected: Bool
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: section.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? theme.onAccent : theme.secondaryLabel)
                .frame(width: 18)
            Text(model.strings.t(section.titleKey))
                .font(.system(size: 13, weight: selected ? .semibold : .medium, design: theme.typography.design))
                .foregroundStyle(selected ? theme.onAccent : theme.label)
            Spacer(minLength: 4)
            if count > 0 {
                Text(verbatim: "\(count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(selected ? theme.onAccent.opacity(0.85) : theme.secondaryLabel)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? theme.accentFill : (hovering ? theme.fill : Color.clear))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

// MARK: - Detail column

struct DetailColumn: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme

    var body: some View {
        ZStack {
            theme.windowBackground.ignoresSafeArea()
            Group {
                if let host = model.currentHost {
                    HostAppsView(host: host)
                } else {
                    HostsHomeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar { toolbarContent }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: Text(model.strings.t("hosts.search")))
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button {
                    model.activeSheet = .addHost
                } label: {
                    Label(model.strings.t("hosts.add"), systemImage: "plus")
                }
                Button {
                    model.refreshAll()
                } label: {
                    Label(model.strings.t("hosts.refresh"), systemImage: "arrow.clockwise")
                }
                Divider()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { model.settings.cleanHostCards.toggle() }
                } label: {
                    Label(model.strings.t("hosts.cleanToggle"), systemImage: model.settings.cleanHostCards ? "checkmark.circle.fill" : "circle")
                }
                Divider()
                Button {
                    model.launchDemoStream(hostName: "MoonArc", appName: "Moonrise Meadow")
                    NotificationCenter.default.post(name: .moonArcOpenStream, object: nil)
                } label: {
                    Label(model.strings.t("stream.demo"), systemImage: "play.rectangle")
                }
                Divider()
                SettingsLink {
                    Label(model.strings.t("sidebar.settings"), systemImage: "gearshape")
                }
            } label: {
                Label(model.strings.t("hosts.menu"), systemImage: "ellipsis.circle")
            }
            .help(model.strings.t("hosts.menu"))
        }
    }
}

// MARK: - Hosts home

struct HostsHomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: model.settings.cleanHostCards ? 280 : 316, maximum: 520), spacing: 16, alignment: .top)]
    }

    private var titleKey: String {
        switch model.sidebar {
        case .hosts: return "hosts.title"
        case .favorites: return "hosts.favorites.title"
        case .recents: return "hosts.recents.title"
        }
    }

    private var subtitleKey: String {
        switch model.sidebar {
        case .hosts: return "hosts.subtitle"
        case .favorites: return "hosts.favorites.subtitle"
        case .recents: return "hosts.recents.subtitle"
        }
    }

    var body: some View {
        let hosts = model.hosts(for: model.sidebar)
        MoonScroll {
            VStack(alignment: .leading, spacing: 18) {
                header
                if hosts.isEmpty {
                    emptyState
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(hosts) { host in
                            HostCardView(host: host, clean: model.settings.cleanHostCards) {
                                open(host)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 40)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func open(_ host: Host) {
        if reduceMotion {
            model.path = [host.id]
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
                model.path = [host.id]
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.strings.t(titleKey))
                        .font(.system(size: 32, weight: .heavy, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Text(model.strings.t(subtitleKey))
                        .font(.system(size: 13, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    MoonButton(title: model.strings.t("hosts.refresh"), systemImage: "arrow.clockwise", kind: .ghost) {
                        model.refreshAll()
                    }
                    // The empty state carries the primary action when there is nothing to show.
                    MoonButton(title: model.strings.t("hosts.add"), systemImage: "plus", kind: emptyStateOwnsPrimary ? .soft : .primary) {
                        model.activeSheet = .addHost
                    }
                }
            }
            if !model.searchText.trimmed.isEmpty {
                Text(model.strings.f("hosts.search.results", model.searchText.trimmed))
                    .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
            }
        }
    }

    private var emptyStateOwnsPrimary: Bool {
        model.hosts(for: model.sidebar).isEmpty && model.searchText.trimmed.isEmpty
    }

    @ViewBuilder
    private var emptyState: some View {
        let searching = !model.searchText.trimmed.isEmpty
        let bodyKey: String = {
            if searching { return "hosts.empty.search.body" }
            switch model.sidebar {
            case .hosts: return model.hosts.isEmpty ? "hosts.empty.body" : "hosts.empty.offline.body"
            case .favorites: return "hosts.empty.fav.body"
            case .recents: return "hosts.empty.recents.body"
            }
        }()
        let titleKey: String = {
            if searching { return "hosts.empty.search.title" }
            switch model.sidebar {
            case .hosts: return model.hosts.isEmpty ? "hosts.empty.title" : "hosts.empty.offline.title"
            case .favorites: return "hosts.empty.fav.title"
            case .recents: return "hosts.empty.recents.title"
            }
        }()
        let symbol: String = {
            if searching { return "magnifyingglass" }
            switch model.sidebar {
            case .hosts: return "desktopcomputer"
            case .favorites: return "star"
            case .recents: return "clock"
            }
        }()
        EmptyStateView(systemImage: symbol, title: model.strings.t(titleKey), message: model.strings.t(bodyKey)) {
            if !searching {
                HStack(spacing: 8) {
                    MoonButton(title: model.strings.t("hosts.add"), systemImage: "plus", kind: .primary) {
                        model.activeSheet = .addHost
                    }
                    if model.hosts.isEmpty {
                        MoonButton(title: model.strings.t("add.demo"), systemImage: "plus.app", kind: .ghost) {
                            model.addDemoHosts()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }
}

struct EmptyStateView<Actions: View>: View {
    let systemImage: String
    let title: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    @Environment(\.moonTheme) private var theme

    var body: some View {
        VStack(spacing: 14) {
            // An empty arc ring: the track with nothing swept yet.
            ZStack {
                ArcRing(online: false, lineWidth: 3)
                Image(systemName: systemImage)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(theme.secondaryLabel)
            }
            .frame(width: 72, height: 72)
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Text(message)
                    .font(.system(size: 13, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 340)
            }
            actions()
                .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: 460)
    }
}
