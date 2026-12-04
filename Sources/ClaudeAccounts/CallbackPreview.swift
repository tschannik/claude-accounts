import Foundation

/// A display-only summary. The original URL stays in memory for delivery.
func callbackPreview(_ url: URL) -> String {
    guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return "claude:" }
    parts.user = nil
    parts.password = nil
    parts.port = nil
    parts.query = nil
    parts.fragment = nil
    return parts.string ?? "claude:"
}
