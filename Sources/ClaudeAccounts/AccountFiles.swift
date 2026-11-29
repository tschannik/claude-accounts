import Foundation

/// Derive deletion targets from a validated name. The registry alone cannot establish ownership.
enum AccountFiles {
    private static func isLink(_ path: String) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    static func ownsCopy(_ a: Account, root: String = Paths.root) -> Bool {
        let apps = root + "/apps"
        let directory = apps + "/" + a.name
        guard a.dataDir != nil, Registry.validName(a.name),
              a.appPath == directory + "/Claude.app" else { return false }
        return ![root, apps, directory, a.appPath].contains(where: isLink)
    }

    static func canManageLauncher(_ a: Account, launchers: String = Paths.launchers) -> Bool {
        Registry.validName(a.name) && !isLink((launchers as NSString).deletingLastPathComponent) && !isLink(launchers)
    }

    static func remove(_ a: Account, root: String = Paths.root, launchers: String = Paths.launchers) throws {
        if ownsCopy(a, root: root) {
            try removeIfPresent(a.appPath)
            // rmdir only removes an empty directory. Sibling files belong to the user.
            _ = rmdir((a.appPath as NSString).deletingLastPathComponent)
        }
        if canManageLauncher(a, launchers: launchers) {
            try removeIfPresent(launchers + "/Claude " + a.name + ".app")
        }
    }

    static func removeIfPresent(_ path: String) throws {
        do { try FileManager.default.removeItem(atPath: path) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
}
