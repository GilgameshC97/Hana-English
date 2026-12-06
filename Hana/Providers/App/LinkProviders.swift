import Foundation

nonisolated final class LinkProvider: VideoProvider, @unchecked Sendable {
    let id: ProviderID
    let displayName: String
    let capabilities: ProviderCapabilities = [.search]

    private let configuration: ProviderSourceConfiguration

    init(configuration: ProviderSourceConfiguration) {
        self.configuration = configuration
        self.id = configuration.providerID
        self.displayName = configuration.name
    }

    func search(_ query: SearchQuery) async throws -> SearchPage {
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let base = URL(string: configuration.baseURL),
              let scheme = base.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              base.host != nil else {
            return .empty(page: query.page)
        }

        let url: URL
        if configuration.kind == .hentaiAtHomeLink {
            var components = URLComponents(string: "https://e-hentai.org/")
            components?.queryItems = [URLQueryItem(name: "f_search", value: text)]
            guard let searchURL = components?.url else { return .empty(page: query.page) }
            url = searchURL
        } else {
            var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
            let path = configuration.searchEndpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !path.isEmpty {
                components?.path = base.path + (base.path.hasSuffix("/") ? "" : "/") + path
            }
            components?.queryItems = [URLQueryItem(name: "q", value: text)]
            guard let searchURL = components?.url else { return .empty(page: query.page) }
            url = searchURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let html = String(data: data, encoding: .utf8) else { return .empty(page: query.page) }

        let pattern = #"(?:<a[^>]+href=["']([^"']+)["'][^>]*>[^<]*<[^>]*>([^<]+)<|<title>([^<]+)</title>)"#
        let regex = try NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        var seen = Set<String>()
        let items = matches.prefix(30).compactMap { match -> MediaItemSummary? in
            let titleRange = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
            guard titleRange.location != NSNotFound,
                  let titleRangeInHTML = Range(titleRange, in: html) else { return nil }
            let title = String(html[titleRangeInHTML]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }

            var detailURL = url
            if match.range(at: 1).location != NSNotFound,
               let hrefRange = Range(match.range(at: 1), in: html),
               let resolved = URL(string: String(html[hrefRange]), relativeTo: url)?.absoluteURL {
                detailURL = resolved
            }
            guard seen.insert(detailURL.absoluteString).inserted else { return nil }
            return MediaItemSummary(
                ref: MediaItemRef(providerID: id, itemID: detailURL.absoluteString),
                title: title,
                kind: .other,
                subtitle: displayName
            )
        }
        return SearchPage(items: items, page: query.page, hasMore: false, totalCount: items.count)
    }

    func details(for ref: MediaItemRef) async throws -> MediaItemDetail {
        throw VideoProviderError.unsupported("link-only source details")
    }

    func streams(for ref: MediaItemRef) async throws -> [StreamSource] {
        throw VideoProviderError.unsupported("link-only source playback")
    }

    func testConnection() async -> (success: Bool, message: String) {
        guard let base = URL(string: configuration.baseURL),
              let scheme = base.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              base.host != nil else {
            return (false, "Invalid URL")
        }
        var request = URLRequest(url: base)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 12
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let success = (200..<400).contains(status)
            return (success, success ? "Connected (HTTP \(status))" : "Connection failed (HTTP \(status))")
        } catch {
            return (false, "Connection failed: \(error.localizedDescription)")
        }
    }
}

nonisolated final class FeedProvider: VideoProvider, @unchecked Sendable {
    let id: ProviderID
    let displayName: String
    let capabilities: ProviderCapabilities = [.search]

    private let configuration: ProviderSourceConfiguration

    init(configuration: ProviderSourceConfiguration) {
        self.configuration = configuration
        self.id = configuration.providerID
        self.displayName = configuration.name
    }

    func search(_ query: SearchQuery) async throws -> SearchPage {
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let base = URL(string: configuration.baseURL),
              let scheme = base.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              base.host != nil else {
            return .empty(page: query.page)
        }

        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
        let path = configuration.searchEndpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !path.isEmpty {
            components?.path = base.path + (base.path.hasSuffix("/") ? "" : "/") + path
        }
        components?.queryItems = [URLQueryItem(name: "q", value: text)]
        guard let url = components?.url else { return .empty(page: query.page) }

        let (data, _) = try await URLSession.shared.data(from: url)
        if let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let items = json.prefix(30).compactMap { item -> MediaItemSummary? in
                guard let title = item["title"] as? String,
                      let urlString = item["url"] as? String,
                      let detailURL = URL(string: urlString) else { return nil }
                return MediaItemSummary(
                    ref: MediaItemRef(providerID: id, itemID: detailURL.absoluteString),
                    title: title,
                    kind: .other,
                    coverURL: (item["cover"] as? String).flatMap(URL.init(string:)),
                    subtitle: displayName
                )
            }
            return SearchPage(items: items, page: query.page, hasMore: false, totalCount: items.count)
        }

        let parser = FeedXMLParser(data: data)
        let items = parser.items.prefix(30).map { item in
            MediaItemSummary(
                ref: MediaItemRef(providerID: id, itemID: item.url.absoluteString),
                title: item.title,
                kind: .other,
                coverURL: item.coverURL,
                subtitle: displayName
            )
        }
        return SearchPage(items: items, page: query.page, hasMore: false, totalCount: items.count)
    }

    func details(for ref: MediaItemRef) async throws -> MediaItemDetail {
        throw VideoProviderError.unsupported("feed source details")
    }

    func streams(for ref: MediaItemRef) async throws -> [StreamSource] {
        throw VideoProviderError.unsupported("feed source playback")
    }

    func testConnection() async -> (success: Bool, message: String) {
        guard let base = URL(string: configuration.baseURL),
              let scheme = base.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              base.host != nil else {
            return (false, "Invalid URL")
        }
        var request = URLRequest(url: base)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 12
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let success = (200..<400).contains(status)
            return (success, success ? "Connected (HTTP \(status))" : "Connection failed (HTTP \(status))")
        } catch {
            return (false, "Connection failed: \(error.localizedDescription)")
        }
    }
}

private final class FeedXMLParser: NSObject, XMLParserDelegate, @unchecked Sendable {
    struct Item: Sendable {
        let title: String
        let url: URL
        let coverURL: URL?
    }

    private(set) var items: [Item] = []
    private var currentTitle: String?
    private var currentURL: URL?
    private var currentCoverURL: URL?
    private var currentText = ""
    private var isTitle = false
    private var isLink = false

    init(data: Data) {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentText = ""
        isTitle = elementName.lowercased() == "title"
        isLink = elementName.lowercased() == "link"
        if elementName.lowercased() == "enclosure",
           let url = attributeDict["url"].flatMap(URL.init(string:)) {
            currentCoverURL = url
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let value = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        if isTitle { currentTitle = value }
        if isLink, let url = URL(string: value) { currentURL = url }
        if elementName.lowercased() == "item",
           let title = currentTitle,
           let url = currentURL {
            items.append(Item(title: title, url: url, coverURL: currentCoverURL))
            currentTitle = nil
            currentURL = nil
            currentCoverURL = nil
        }
        currentText = ""
        isTitle = false
        isLink = false
    }
}
