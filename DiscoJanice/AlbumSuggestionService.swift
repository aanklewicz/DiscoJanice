import SwiftUI
import Foundation
import Security

/// Stores the user's Discogs personal access token in the Keychain. The item is marked
/// synchronizable so it follows the user to their other devices via iCloud Keychain,
/// the same way the username follows them via NSUbiquitousKeyValueStore.
public enum DiscogsTokenStore {
    private static let service = "com.neveradtofight.DiscoJanice.discogs"
    private static let account = "personal-access-token"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
        ]
    }

    public static var token: String {
        get {
            var query = baseQuery
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data,
                  let value = String(data: data, encoding: .utf8) else { return "" }
            return value
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            SecItemDelete(baseQuery as CFDictionary)
            guard !trimmed.isEmpty else { return }
            var attributes = baseQuery
            attributes[kSecAttrSynchronizable as String] = kCFBooleanTrue
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            attributes[kSecValueData as String] = Data(trimmed.utf8)
            SecItemAdd(attributes as CFDictionary, nil)
        }
    }
}

public struct CachedAlbum: Codable {
    public let title: String
    public let artist: String
    /// Discogs cover art URL (from basic_information.cover_image). Optional so previously
    /// cached collections, saved before this field existed, still decode cleanly.
    public let coverImage: String?

    public init(title: String, artist: String, coverImage: String? = nil) {
        self.title = title
        self.artist = artist
        self.coverImage = coverImage
    }
}

public struct CollectionCache: Codable {
    public let username: String
    public let albums: [CachedAlbum]
    public let lastUpdated: Date
}

public struct HistoryEntry: Codable, Identifiable {
    public let id: UUID
    public let title: String
    public let artist: String
    public let selectedAt: Date

    public init(title: String, artist: String, selectedAt: Date = Date()) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.selectedAt = selectedAt
    }
}

public struct AlbumSuggestion {
    public let title: String
    public let artist: String
    public let coverURL: String?
    public let musicURL: String?

    public init(title: String, artist: String, coverURL: String?, musicURL: String?) {
        self.title = title
        self.artist = artist
        self.coverURL = coverURL
        self.musicURL = musicURL
    }
}

public final class AlbumSuggestionService {

    public enum ServiceError: Error, LocalizedError {
        case invalidUsername
        case missingToken
        case authenticationFailed
        case userNotFound
        case rateLimited
        case networkFailure(reason: String)
        case parsingFailure(reason: String)
        case noItems
        case outOfRange

        public var errorDescription: String? {
            switch self {
            case .invalidUsername:
                return "The provided username is invalid."
            case .missingToken:
                return "Discogs now requires a personal access token. Add one in Settings."
            case .authenticationFailed:
                return "Discogs rejected your access token. Check it in Settings."
            case .userNotFound:
                return "Discogs couldn't find that username."
            case .rateLimited:
                return "Discogs is rate limiting requests. Try again in a minute."
            case .networkFailure(let reason):
                return "Network failure: \(reason)"
            case .parsingFailure(let reason):
                return "Parsing failure: \(reason)"
            case .noItems:
                return "No items found in the collection."
            case .outOfRange:
                return "Randomly chosen item index is out of range."
            }
        }
    }

    private static let cacheKey = "CollectionCache"
    private static let cacheMaxAge: TimeInterval = 3600 // 1 hour
    private static let historyKey = "SelectionHistory"
    private static let exclusionDaysKey = "ExclusionDays"
    private static let cloud = NSUbiquitousKeyValueStore.default

    public static var exclusionDays: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: exclusionDaysKey)
            return UserDefaults.standard.object(forKey: exclusionDaysKey) != nil ? stored : 3
        }
        set {
            UserDefaults.standard.set(newValue, forKey: exclusionDaysKey)
            cloud.set(newValue, forKey: exclusionDaysKey)
            cloud.synchronize()
        }
    }

    public init() {}

    // MARK: - Cache

    public static func loadCache() -> CollectionCache? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(CollectionCache.self, from: data)
    }

    /// Returns the Discogs cover art URL for an album in the cached collection,
    /// matched by artist + title. Used so History can reuse Discogs art instead of
    /// re-matching against iTunes.
    public static func cachedCoverImage(title: String, artist: String) -> String? {
        loadCache()?.albums.first { $0.title == title && $0.artist == artist }?.coverImage
    }

    private static func saveCache(_ cache: CollectionCache) {
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private func isCacheValid(for username: String) -> Bool {
        guard let cache = Self.loadCache(),
              cache.username == username else { return false }
        return Date().timeIntervalSince(cache.lastUpdated) < Self.cacheMaxAge
    }

    // MARK: - History

    public static func loadHistory() -> [HistoryEntry] {
        guard let data = UserDefaults.standard.data(forKey: historyKey) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    public static func saveHistory(_ history: [HistoryEntry]) {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
            cloud.set(data, forKey: historyKey)
            cloud.synchronize()
        }
    }

    public static func loadCloudHistory() -> [HistoryEntry] {
        guard let data = cloud.data(forKey: historyKey) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    public static func mergeHistory() -> [HistoryEntry] {
        let local = loadHistory()
        let remote = loadCloudHistory()
        let localIDs = Set(local.map { $0.id })
        let newRemote = remote.filter { !localIDs.contains($0.id) }
        let merged = (local + newRemote).sorted { $0.selectedAt > $1.selectedAt }
        // Only persist when the remote actually contributed new entries. mergeHistory
        // runs on every iCloud change notification; unconditionally calling saveHistory
        // here wrote back to NSUbiquitousKeyValueStore and called synchronize() every
        // time, which could re-trigger the change notification and create a write/notify
        // feedback loop. Local-only selections are already persisted by recordSelection.
        if !newRemote.isEmpty {
            saveHistory(merged)
        }
        return merged
    }

    public static func recordSelection(title: String, artist: String) {
        var history = loadHistory()
        history.insert(HistoryEntry(title: title, artist: artist), at: 0)
        saveHistory(history)
    }

    private func recentlySelectedTitles() -> Set<String> {
        let days = Self.exclusionDays
        guard days > 0 else { return [] }
        let cutoff = Date().addingTimeInterval(-TimeInterval(days) * 24 * 3600)
        let recent = Self.loadHistory().filter { $0.selectedAt > cutoff }
        return Set(recent.map { "\($0.artist)|\($0.title)" })
    }

    // MARK: - Fetch all albums from Discogs

    private func fetchAllAlbums(for username: String) async throws -> [CachedAlbum] {
        let itemsPerPage = 100

        // Fetch first page to get total count
        var components = URLComponents(string: "https://api.discogs.com/users/\(username)/collection/folders/0/releases")!
        components.queryItems = [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "per_page", value: String(itemsPerPage))
        ]

        let firstData = try await discogsData(from: components.url!)
        guard let firstJson = try? JSONSerialization.jsonObject(with: firstData, options: []) as? [String: Any] else {
            throw ServiceError.parsingFailure(reason: "Failed to parse first page JSON")
        }

        guard let pagination = firstJson["pagination"] as? [String: Any],
              let totalItems = pagination["items"] as? Int,
              totalItems > 0 else {
            throw ServiceError.noItems
        }

        let totalPages = (totalItems + itemsPerPage - 1) / itemsPerPage

        var allAlbums: [CachedAlbum] = []

        // Parse first page
        if let releases = firstJson["releases"] as? [[String: Any]] {
            allAlbums.append(contentsOf: parseReleases(releases))
        }

        // Fetch remaining pages. stride (not 2...totalPages) so a single-page collection
        // yields an empty loop instead of trapping on an invalid 2...1 range.
        for page in stride(from: 2, through: totalPages, by: 1) {
            var pageComponents = URLComponents(string: "https://api.discogs.com/users/\(username)/collection/folders/0/releases")!
            pageComponents.queryItems = [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "per_page", value: String(itemsPerPage))
            ]

            let pageData = try await discogsData(from: pageComponents.url!)
            if let pageJson = try? JSONSerialization.jsonObject(with: pageData, options: []) as? [String: Any],
               let releases = pageJson["releases"] as? [[String: Any]] {
                allAlbums.append(contentsOf: parseReleases(releases))
            }
        }

        return allAlbums
    }

    private func parseReleases(_ releases: [[String: Any]]) -> [CachedAlbum] {
        releases.compactMap { release in
            guard let basicInfo = release["basic_information"] as? [String: Any],
                  let rawTitle = basicInfo["title"] as? String,
                  let artists = basicInfo["artists"] as? [[String: Any]],
                  let firstArtist = artists.first,
                  let rawArtist = firstArtist["name"] as? String else {
                return nil
            }
            let title = Self.stripTrailingNumberSuffix(from: rawTitle)
            let artist = Self.stripTrailingNumberSuffix(from: rawArtist)
            // Discogs provides the cover art URL right here; prefer the full-size
            // cover_image and fall back to the smaller thumb when it's missing/empty.
            let coverImage = (basicInfo["cover_image"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (basicInfo["thumb"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return CachedAlbum(title: title, artist: artist, coverImage: coverImage)
        }
    }

    /// Refreshes the cache if stale (>1 hour) or missing, then returns the cached collection.
    public func refreshCacheIfNeeded(for username: String) async throws -> CollectionCache {
        guard !username.isEmpty else { throw ServiceError.invalidUsername }

        if isCacheValid(for: username), let cache = Self.loadCache() {
            return cache
        }

        return try await forceRefresh(for: username)
    }

    /// Always fetches from the API regardless of cache age.
    public func forceRefresh(for username: String) async throws -> CollectionCache {
        guard !username.isEmpty else { throw ServiceError.invalidUsername }

        let albums = try await fetchAllAlbums(for: username)
        let cache = CollectionCache(username: username, albums: albums, lastUpdated: Date())
        Self.saveCache(cache)
        return cache
    }

    // MARK: - Suggest random album (from cache)

    public func suggestRandomAlbum(for username: String) async throws -> AlbumSuggestion {
        let cache = try await refreshCacheIfNeeded(for: username)

        guard !cache.albums.isEmpty else {
            throw ServiceError.noItems
        }

        let recentKeys = recentlySelectedTitles()
        let eligible = cache.albums.filter { !recentKeys.contains("\($0.artist)|\($0.title)") }
        // Fall back to full collection if everything was recently played
        let pool = eligible.isEmpty ? cache.albums : eligible
        let randomAlbum = pool.randomElement()!
        let title = randomAlbum.title
        let artist = randomAlbum.artist

        // Album art comes straight from Discogs — no fuzzy iTunes string matching.
        // Apple Music links aren't in the Discogs data, so we still query iTunes for the
        // play link, and use its artwork only as a fallback when Discogs has no cover.
        let (itunesCover, musicURL) = await lookupArtwork(title: title, artist: artist)
        let coverURL = randomAlbum.coverImage ?? itunesCover

        return AlbumSuggestion(title: title, artist: artist, coverURL: coverURL, musicURL: musicURL)
    }

    // MARK: - Artwork lookup

    /// Looks up Apple Music artwork and album URL for a given album via the iTunes
    /// Search API, without touching the cache or selection history. Returns nils on
    /// any failure so callers can still display the album without artwork.
    public func lookupArtwork(title: String, artist: String) async -> (coverURL: String?, musicURL: String?) {
        let artistTerm = artist.replacingOccurrences(of: "&", with: "and")
        let titleTerm = title.replacingOccurrences(of: "&", with: "and")
        let searchTerm = "\(artistTerm) \(titleTerm)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""

        guard !searchTerm.isEmpty,
              let itunesURL = URL(string: "https://itunes.apple.com/search?term=\(searchTerm)&entity=album") else {
            return (nil, nil)
        }

        guard
            let (itunesData, _) = try? await urlSessionData(from: itunesURL),
            let itunesJson = try? JSONSerialization.jsonObject(with: itunesData, options: []) as? [String: Any],
            let results = itunesJson["results"] as? [[String: Any]],
            let firstResult = results.first
        else {
            return (nil, nil)
        }

        let artworkUrl100 = firstResult["artworkUrl100"] as? String
        let collectionViewUrl = firstResult["collectionViewUrl"] as? String
        let artwork300 = artworkUrl100?.replacingOccurrences(of: "100x100", with: "300x300")
        return (artwork300, collectionViewUrl)
    }

    // MARK: - Helpers

    private static var userAgent: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        return "DiscoJanice/\(version) +https://github.com/aanklewicz/DiscoJanice"
    }

    /// Discogs requires authentication on every API request. Sends the user's personal
    /// access token plus an identifying User-Agent, and maps HTTP errors to ServiceError
    /// so the UI can say what went wrong instead of failing silently.
    private func discogsData(from url: URL) async throws -> Data {
        let token = DiscogsTokenStore.token
        guard !token.isEmpty else { throw ServiceError.missingToken }

        var request = URLRequest(url: url)
        request.setValue("Discogs token=\(token)", forHTTPHeaderField: "Authorization")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ServiceError.networkFailure(reason: error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse {
            switch http.statusCode {
            case 200..<300: break
            case 401, 403: throw ServiceError.authenticationFailed
            case 404: throw ServiceError.userNotFound
            case 429: throw ServiceError.rateLimited
            default: throw ServiceError.networkFailure(reason: "Discogs returned HTTP \(http.statusCode)")
            }
        }
        return data
    }

    private func urlSessionData(from url: URL) async throws -> (Data, URLResponse) {
        do {
            return try await URLSession.shared.data(from: url)
        } catch {
            throw ServiceError.networkFailure(reason: error.localizedDescription)
        }
    }

    private static func stripTrailingNumberSuffix(from string: String) -> String {
        // regex: " *\\([0-9]*\\)$" - remove trailing space(s) + (number)
        let pattern = #" *\([0-9]*\)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return string
        }
        let range = NSRange(string.startIndex..<string.endIndex, in: string)
        let modString = regex.stringByReplacingMatches(in: string, options: [], range: range, withTemplate: "")
        return modString
    }
}
