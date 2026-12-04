import Foundation

@main
struct Regression {
    static func main() throws {
        let fs = FileManager.default
        let root = Paths.root
        // The shell harness supplies a fresh directory to keep tests separate from real profiles.
        guard let temp = ProcessInfo.processInfo.environment["CLAUDE_ACCOUNTS_TEST_DIR"],
              root == temp + "/state" else { fatalError("Run tests/regression.sh") }
        let apps = root + "/apps"
        let launchers = temp + "/Applications/Claude Accounts"
        let original = temp + "/Applications/Claude.app"
        let data = temp + "/data"
        let profile = Account(name: "work", dataDir: data, appPath: apps + "/work/Claude.app")
        let personal = Account(name: "personal", dataDir: nil, appPath: original)
        func mkdir(_ path: String) throws {
            try fs.createDirectory(atPath: path, withIntermediateDirectories: true)
        }
        func exists(_ path: String) -> Bool { fs.fileExists(atPath: path) }
        func remove(_ account: Account) throws {
            try AccountFiles.remove(account, root: root, launchers: launchers)
        }

        try mkdir(original)
        try mkdir(data)
        try mkdir(launchers + "/Claude personal.app")
        try remove(personal)
        precondition(exists(original) && !exists(launchers + "/Claude personal.app"))

        try mkdir(profile.appPath)
        try mkdir(apps + "/work/sibling")
        try mkdir(launchers + "/Claude work.app")
        try remove(profile)
        precondition(!exists(profile.appPath) && !exists(launchers + "/Claude work.app"))
        precondition(exists(apps + "/work/sibling") && exists(data))
        try remove(profile) // Interrupted removal can be retried.

        let external = temp + "/external"
        try mkdir(external + "/Claude.app")
        try remove(Account(name: "work", dataDir: data, appPath: external + "/Claude.app"))
        precondition(exists(external + "/Claude.app"))
        try fs.createSymbolicLink(atPath: apps + "/linked", withDestinationPath: external)
        try remove(Account(name: "linked", dataDir: data, appPath: apps + "/linked/Claude.app"))
        precondition(exists(external + "/Claude.app"))
        try mkdir(external + "/Claude work.app")
        let redirected = temp + "/Applications/redirected"
        try fs.createSymbolicLink(atPath: redirected, withDestinationPath: external)
        try AccountFiles.remove(profile, root: root, launchers: redirected)
        precondition(exists(external + "/Claude work.app"))
        precondition(!Registry.validName("../work") && !Registry.validName("work\n"))

        precondition(callbackPreview(URL(string: "claude://login/callback?item=omitted#hidden")!) == "claude://login/callback")
        precondition(callbackPreview(URL(string: "claude://name:password@login:123/a%2Fb?item=omitted")!) == "claude://login/a%2Fb")

        log("link received")
        log("link received: claude://login/callback?code=private-query#private-fragment")
        log("deliver to work: CLAUDE:private-path")
        log("deliver to work")
        let journal = try String(contentsOfFile: Paths.log, encoding: .utf8)
        precondition(journal.contains("link received") && journal.contains("deliver to work"))
        precondition(!journal.contains("private-") && !journal.lowercased().contains("claude:"))
        print("Passed account removal, stale paths, symlink handling, retry and callback privacy checks.")
    }
}
