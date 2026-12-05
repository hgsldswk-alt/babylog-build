import Foundation

enum WidgetRoute: String, CaseIterable {
    case quickFeed = "feed"
    case expandedFeed = "home-feed"
    case expandedDiaper = "home-diaper"
    case expandedMom = "home-mom"
    case lockDiaper = "lock-diaper"

    private static let scheme = "com.hgsldswk.babylog"

    var url: URL { URL(string: "\(Self.scheme)://widget/\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == "widget",
              url.query == nil, url.fragment == nil, url.user == nil,
              url.password == nil, url.port == nil else { return nil }
        self.init(rawValue: String(url.path.dropFirst()))
    }
}
