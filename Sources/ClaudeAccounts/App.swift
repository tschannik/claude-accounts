import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI rebuilds the menu bar now and then; hide the unneeded Edit and View menus again each time.
        NotificationCenter.default.addObserver(forName: NSApplication.didUpdateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { hideUnneededMenus() }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            let m = Manager.shared
            for url in urls {
                switch url.scheme {
                case "claude": m.route(url)
                case "claudeaccounts": // claudeaccounts://launch/<name>, from the per-account launcher apps
                    if url.host == "launch", let a = m.accounts.first(where: { $0.name == url.lastPathComponent }) {
                        m.startReportingErrors(a)
                    }
                default: break
                }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Hides the Edit and View menus (found by their contents, not their titles, so it works in any language). Hidden, not
/// removed: the Cmd-C/V/X/A shortcuts must keep working in text fields.
@MainActor
func hideUnneededMenus() {
    for item in NSApp.mainMenu?.items ?? [] where !item.isHidden {
        guard let items = item.submenu?.items else { continue }
        let actions = items.compactMap(\.action)
        // Edit has the standard paste action; View is left holding nothing but separators
        if actions.contains(#selector(NSText.paste(_:))) || items.allSatisfy(\.isSeparatorItem) { item.isHidden = true }
    }
}

enum Links { static let repo = URL(string: "https://github.com/mesummer/claude-accounts")! }

@MainActor
func showAbout() {
    let para = NSMutableParagraphStyle(); para.alignment = .center
    let credits = NSMutableAttributedString(
        string: "Run several Claude desktop accounts side by side, and send every claude:// link to the right one.\n\nUnofficial, not affiliated with Anthropic.\n",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .paragraphStyle: para, .foregroundColor: NSColor.labelColor])
    credits.append(NSAttributedString(string: "github.com/mesummer/claude-accounts",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .paragraphStyle: para, .link: Links.repo]))
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
}

/// "Accounts" menu: start or show each account with ⌘1...⌘9, and the link-routing switch.
struct AccountCommands: Commands {
    @ObservedObject var m = Manager.shared
    var body: some Commands {
        CommandMenu("Accounts") {
            ForEach(Array(m.accounts.prefix(9).enumerated()), id: \.element.id) { i, a in
                Button((m.running[a.name] != nil ? "Show " : "Start ") + a.name) { m.startReportingErrors(a) }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
            }
            if !m.accounts.isEmpty { Divider() }
            Toggle("Ask Which Account for Links", isOn: Binding(get: { m.routingOn }, set: { m.setRouting($0) }))
        }
    }
}

struct ClaudeAccountsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("Claude Accounts", id: "main") {
            ContentView()
                .environmentObject(Manager.shared)
                .frame(width: 520)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Claude Accounts") { showAbout() }
                #if canImport(Sparkle)
                Button("Check for Updates…") { Updates.shared.checkNow() }.disabled(!Updates.shared.enabled)
                #endif
            }
            CommandGroup(replacing: .newItem) {
                Button("Add Account…") { Manager.shared.showAdd = true }.keyboardShortcut("n")
            }
            CommandGroup(replacing: .toolbar) {}
            CommandGroup(replacing: .sidebar) {}
            AccountCommands()
            CommandGroup(replacing: .help) {
                Link("Claude Accounts on GitHub", destination: Links.repo)
                Link("Release Notes", destination: Links.repo.appendingPathComponent("releases"))
                Link("Report an Issue…", destination: Links.repo.appendingPathComponent("issues/new"))
            }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.count > 1 {
            switch args[1] {
            case "--claim": // run by the LaunchAgent: idempotently put this app back as claude:// handler
                let id = Bundle.main.bundleIdentifier ?? "dev.yannik.claude-accounts"
                let cur = LSCopyDefaultHandlerForURLScheme("claude" as CFString)?.takeRetainedValue() as String?
                if cur != id {
                    log("claim: \(cur ?? "none") -> \(id)")
                    LSSetDefaultHandlerForURLScheme("claude" as CFString, id as CFString)
                }
                exit(0)
            case "--render-app-icon": // build-time: ClaudeAccounts --render-app-icon out.icns
                if args.count == 4, let artwork = NSImage(contentsOfFile: args[3]) {
                    exit(MainActor.assumeIsolated { writeAppIcon(to: args[2], artwork: artwork) } ? 0 : 1)
                }
                _ = NSApplication.shared
                exit(args.count > 2 && MainActor.assumeIsolated({ writeAppIcon(to: args[2]) }) ? 0 : 1)
            case "--render-readme-assets": // docs build: ClaudeAccounts --render-readme-assets <dir>
                _ = NSApplication.shared
                exit(args.count > 2 && MainActor.assumeIsolated({ renderReadmeAssets(to: args[2]) }) ? 0 : 1)
            case "--render-dmg-background": // build-time: ClaudeAccounts --render-dmg-background <dir>
                _ = NSApplication.shared
                exit(args.count > 2 && MainActor.assumeIsolated({ renderDmgBackground(to: args[2]) }) ? 0 : 1)
            default: break
            }
        }
        ClaudeAccountsApp.main()
    }
}
