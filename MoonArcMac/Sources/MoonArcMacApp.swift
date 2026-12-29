//
//  MoonArcMacApp.swift
//  MoonArc for macOS
//
//  App entry point: WindowGroup (main library), Settings scene, stream
//  window scene, menu commands, deep links and headless --selftest/--capture
//  harnesses.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Launch options

struct LaunchOptions {
    var demo = false
    var ephemeral = false
    var selftest = false
    var captureDirectory: URL? = nil
    var auditDirectory: URL? = nil

    static func parse() -> LaunchOptions {
        var options = LaunchOptions()
        let args = CommandLine.arguments
        let env = ProcessInfo.processInfo.environment
        if env["MOONARC_DEMO"] == "1" || args.contains("--demo") { options.demo = true }
        if args.contains("--ephemeral") { options.ephemeral = true }
        if args.contains("--selftest") {
            options.selftest = true
            options.ephemeral = true
        }
        if let index = args.firstIndex(of: "--capture"), index + 1 < args.count {
            options.captureDirectory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
            options.ephemeral = true
        }
        if let index = args.firstIndex(of: "--audit"), index + 1 < args.count {
            options.auditDirectory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
            options.ephemeral = true
        }
        return options
    }
}

// MARK: - App delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = LaunchOptions.parse()
        let env = ProcessInfo.processInfo.environment
        if options.selftest {
            if env["MOONARC_DATA_DIR"] == nil {
                let dir = NSTemporaryDirectory() + "moonarc-selftest-\(getpid())"
                setenv("MOONARC_DATA_DIR", dir, 1)
            }
            let report = SelfTest.runAll()
            let text = report.textReport()
            print(text)
            fflush(stdout)
            try? text.write(to: AppPaths.baseDirectory.appendingPathComponent("selftest_results.txt"), atomically: true, encoding: .utf8)
            exit(report.passed ? 0 : 1)
        }
        if let dir = options.captureDirectory {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                SnapshotRenderer.capture(to: dir)
                exit(0)
            }
        }
        if let dir = options.auditDirectory {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                SnapshotRenderer.audit(to: dir)
                exit(0)
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let model = model {
            urls.forEach { model.handleIncomingURL($0) }
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func flushPendingURLs() {
        guard let model = model else { return }
        pendingURLs.forEach { model.handleIncomingURL($0) }
        pendingURLs.removeAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

// MARK: - App

@main
struct MoonArcMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel
    private let options: LaunchOptions

    init() {
        let options = LaunchOptions.parse()
        self.options = options
        _model = StateObject(wrappedValue: AppModel(demo: options.demo, ephemeral: options.ephemeral))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .onAppear {
                    appDelegate.model = model
                    model.bootstrap()
                    appDelegate.flushPendingURLs()
                }
        }
        .defaultSize(width: 1220, height: 790)
        .commands { MoonArcCommands() }

        Settings {
            SettingsView()
                .environmentObject(model)
        }

        WindowGroup("MoonArc Stream", id: StreamWindowID.id) {
            StreamWindowHost()
                .environmentObject(model)
        }
        .defaultSize(width: 1120, height: 680)
    }
}

// MARK: - Menu commands

struct MoonArcCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add PC…") {
                NotificationCenter.default.post(name: .moonArcAddHost, object: nil)
            }
            .keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(after: .toolbar) {
            Divider()
            Button("PCs") {
                NotificationCenter.default.post(name: .moonArcNavigate, object: SidebarSection.hosts.rawValue)
            }
            .keyboardShortcut("1", modifiers: .command)
            Button("Favorites") {
                NotificationCenter.default.post(name: .moonArcNavigate, object: SidebarSection.favorites.rawValue)
            }
            .keyboardShortcut("2", modifiers: .command)
            Button("Recents") {
                NotificationCenter.default.post(name: .moonArcNavigate, object: SidebarSection.recents.rawValue)
            }
            .keyboardShortcut("3", modifiers: .command)
            Divider()
            Button("Refresh PCs") {
                NotificationCenter.default.post(name: .moonArcRefresh, object: nil)
            }
            .keyboardShortcut("r", modifiers: .command)
        }
        CommandMenu("Stream") {
            Button("Watch Demo Stream") {
                NotificationCenter.default.post(name: .moonArcDemoStream, object: nil)
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
        }
    }
}
