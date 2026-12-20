import Foundation

enum Address {
    static func valid(_ url: URL?) -> Bool {
        guard let url, ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
            let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
            (1...65535).contains(url.port ?? 443)
        else { return false }
        return true
    }

    static func resolve(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count < 16384, !text.contains("\\"),
            !text.contains(where: { $0.isNewline }), !text.hasPrefix("/")
        else { return nil }
        let lower = text.lowercased()
        let explicit = lower.hasPrefix("https://") || lower.hasPrefix("http://")
        let host = lower.prefix { !"/?#".contains($0) }
        let port = host.range(of: #"^(localhost|[\w.-]+\.[\w.-]+):\d+$"#, options: .regularExpression) != nil
        if !explicit && !port && lower.range(of: #"^[a-z][a-z0-9+.\-]*:"#, options: .regularExpression) != nil
        {
            return nil
        }
        if explicit
            || (!text.contains(where: { $0.isWhitespace })
                && (host.contains(".") || host == "localhost" || host.hasPrefix("[") || port))
        {
            let url = URL(string: explicit ? text : "https://" + text)
            return valid(url) ? url : nil
        }
        var parts = URLComponents(string: "https://www.google.com/search")!
        parts.queryItems = [URLQueryItem(name: "q", value: text)]
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }
}

struct SleepPolicy {
    var limit = 4
    var idle: TimeInterval = 300
    var enabled = true
    var pressure = false
    var budget: Int { pressure ? min(limit, 2) : limit }

    func due(live: Int, age: TimeInterval) -> Bool {
        enabled && age >= (live > budget ? min(idle, pressure ? 2 : 5) : idle)
    }
}

struct Link: Codable, Equatable {
    var url: URL
    var title: String
}

@MainActor
final class Library {
    static let shared = Library()
    private let defaults: UserDefaults?
    private(set) var bookmarks: [Link] = []
    private(set) var history: [Link] = []
    private(set) var session: [Link] = []
    private var saveWork: DispatchWorkItem?

    init(ephemeral: Bool = false) {
        defaults = ephemeral ? nil : .standard
        guard let defaults else { return }
        func read(_ key: String) -> [Link] {
            guard let data = defaults.data(forKey: key) else { return [] }
            return ((try? JSONDecoder().decode([Link].self, from: data)) ?? []).filter {
                Address.valid($0.url)
            }
        }
        bookmarks = read("bookmarks")
        history = read("history")
        session = read("session")
    }

    func flush() {
        guard let defaults else { return }
        defaults.set(try? JSONEncoder().encode(history), forKey: "history")
    }
    func visit(_ link: Link) {
        history.removeAll { $0.url == link.url }
        history.insert(link, at: 0)
        if history.count > 500 { history.removeLast() }
        guard defaults != nil else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
    func toggle(_ link: Link) {
        if let i = bookmarks.firstIndex(where: { $0.url == link.url }) {
            bookmarks.remove(at: i)
        } else {
            bookmarks.insert(link, at: 0)
        }
        defaults?.set(try? JSONEncoder().encode(bookmarks), forKey: "bookmarks")
    }
    func save(_ items: [Link]) {
        session = items
        defaults?.set(try? JSONEncoder().encode(items), forKey: "session")
    }
    func clear() {
        history.removeAll()
        flush()
        save([])
    }
}
