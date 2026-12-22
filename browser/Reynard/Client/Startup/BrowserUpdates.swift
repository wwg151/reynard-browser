//
//  BrowserUpdates.swift
//  Reynard
//
//  Created by Minh Ton on 21/4/26.
//

import Foundation

final class BrowserUpdates: NSObject {
    static let shared = BrowserUpdates()

    struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let size: Int
            let state: String
        }

        let tagName: String
        let body: String?
        let assets: [Asset]

        fileprivate var commit: String? {
            return BrowserUpdates.commit(fromTag: tagName)
        }

        var version: String {
            let suffix = tagName.hasPrefix("dev-") ? tagName.dropFirst(4) : Substring(tagName)
            return "dev-\(suffix.prefix(7))"
        }

        var pageURL: URL {
            BrowserUpdates.releasesURL.appendingPathComponent("tag").appendingPathComponent(tagName)
        }

        func asset(named name: String) -> Asset? {
            assets.first { $0.name == name && $0.state == "uploaded" }
        }

        func downloadURL(for asset: Asset) -> URL {
            BrowserUpdates.releasesURL.appendingPathComponent("download")
                .appendingPathComponent(tagName).appendingPathComponent(asset.name)
        }
    }

    private struct Comparison: Decodable {
        let status: String
    }

    private static let apiURL = URL(string: "https://api.github.com/repos/wwg151/reynard-browser")!
    private static let releasesURL = URL(string: "https://github.com/wwg151/reynard-browser/releases")!
    private static let feedURL = URL(string: "https://github.com/wwg151/reynard-browser/releases.atom")!

    private(set) var latestRelease: Release?
    var hasUpdate: Bool { latestRelease != nil }
    var cachedReleaseNotes: NSAttributedString?
    private(set) var isUnsupported: Bool = false
    var needsOutdatedVersionAlert = false

    var installedThroughTrollStore: Bool {
        let containerPath = Bundle.main.bundlePath + "/.."
        let hasTrollStoreMarker = access(containerPath + "/_TrollStore", F_OK) == 0
        let hasTrollStoreLiteMarker = access(containerPath + "/_TrollStoreLite", F_OK) == 0
        return hasTrollStoreMarker || hasTrollStoreLiteMarker
    }

    var isJailbreakBuild: Bool {
        let markerPath = Bundle.main.bundlePath + "/jb_ptrace_jit"
        return access(markerPath, F_OK) == 0
    }

    private override init() {
        super.init()

        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? FileManager.default.removeItem(at: docs.appendingPathComponent("Reynard.ipa"))
        }

        fetchUpdates(notifyStart: false)
    }

    enum CheckState {
        case idle, checking, upToDate, available, failed
    }

    static let checkDidChange = Notification.Name("Settings.AppUpdateCheckDidChange")
    private(set) var checkState: CheckState = .idle

    func fetchUpdates(notifyStart: Bool = true) {
        guard checkState != .checking else { return }
        checkState = .checking
        if notifyStart { NotificationCenter.default.post(name: Self.checkDidChange, object: nil) }
        guard let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              (7...40).contains(installed.count), Self.isHexSHA(installed) else {
            finish(.failed)
            return
        }

        let latestURL = Self.apiURL.appendingPathComponent("releases/latest")
        Self.fetch(Release.self, from: latestURL) { [weak self] release in
            guard let self else { return }
            guard let release, let commit = release.commit,
                  release.asset(named: "Reynard-TrollStore.tipa") != nil else {
                // The API is rate limited or blocked on many networks; the release feed is served by github.com itself.
                self.fetchFromFeed(installed: installed)
                return
            }
            if commit.hasPrefix(installed.lowercased()) {
                self.finish(.upToDate)
                return
            }

            // A release can finish after a more recent build. Only offer descendants of the installed build.
            let comparisonURL = Self.apiURL.appendingPathComponent("compare")
                .appendingPathComponent("\(installed.lowercased())...\(commit)")
            Self.fetch(Comparison.self, from: comparisonURL) { [weak self] comparison in
                switch comparison?.status {
                case "behind", "identical":
                    self?.finish(.upToDate)
                default:
                    // "ahead", "diverged", or a comparison the API could not answer: the tags differ, so offer the release.
                    self?.finish(.available, release: release)
                }
            }
        }
    }

    private func fetchFromFeed(installed: String) {
        var request = URLRequest(url: Self.feedURL, timeoutInterval: 15)
        request.setValue("application/atom+xml, application/xml;q=0.9, */*;q=0.8", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self,
                  let response = response as? HTTPURLResponse, response.statusCode == 200,
                  let data else {
                self?.finish(.failed)
                return
            }

            let parser = FeedParser()
            let xml = XMLParser(data: data)
            xml.delegate = parser
            guard xml.parse(), let entry = parser.entries.first,
                  let commit = Self.commit(fromTag: entry.tag) else {
                self.finish(.failed)
                return
            }

            if commit.hasPrefix(installed.lowercased()) {
                self.finish(.upToDate)
                return
            }

            let release = Release(
                tagName: entry.tag,
                body: Self.plainText(fromHTML: entry.notes),
                assets: [Release.Asset(name: "Reynard-TrollStore.tipa", size: 0, state: "uploaded")]
            )
            self.finish(.available, release: release)
        }.resume()
    }

    private func finish(_ state: CheckState, release: Release? = nil) {
        DispatchQueue.main.async {
            if let release, self.latestRelease?.tagName != release.tagName {
                self.latestRelease = release
                self.cachedReleaseNotes = nil
                NotificationCenter.default.post(name: .appUpdateAvailable, object: nil)
            } else if state == .upToDate, self.latestRelease != nil {
                self.latestRelease = nil
                self.cachedReleaseNotes = nil
                NotificationCenter.default.post(name: .appUpdateAvailable, object: nil)
            }
            self.checkState = state
            NotificationCenter.default.post(name: Self.checkDidChange, object: nil)
        }
    }

    private static func commit(fromTag tag: String) -> String? {
        guard tag.hasPrefix("dev-") else { return nil }
        let sha = String(tag.dropFirst(4))
        return sha.count == 40 && isHexSHA(sha) ? sha : nil
    }

    private static func isHexSHA(_ value: String) -> Bool {
        value.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }

    private static func fetch<T: Decodable>(_ type: T.Type, from url: URL, completion: @escaping (T?) -> Void) {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                  let data else {
                completion(nil)
                return
            }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            completion(try? decoder.decode(type, from: data))
        }.resume()
    }

    private static func plainText(fromHTML html: String) -> String {
        var text = html
        for tag in ["<br>", "<br/>", "<br />", "</p>", "</div>", "</li>", "</h1>", "</h2>", "</h3>"] {
            text = text.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Release Feed

private final class FeedParser: NSObject, XMLParserDelegate {
    struct Entry {
        let tag: String
        let notes: String
    }

    private(set) var entries: [Entry] = []

    private var inEntry = false
    private var inContent = false
    private var link: String?
    private var content = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        switch elementName {
        case "entry":
            inEntry = true
            link = nil
            content = ""
        case "link" where inEntry:
            if let href = attributeDict["href"], href.contains("/releases/tag/") {
                link = href
            }
        case "content" where inEntry:
            inContent = true
            content = ""
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inContent {
            content += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch elementName {
        case "content" where inEntry:
            inContent = false
        case "entry":
            inEntry = false
            if let link,
               let tag = link.components(separatedBy: "/releases/tag/").last,
               !tag.isEmpty {
                entries.append(Entry(tag: tag, notes: content))
            }
        default:
            break
        }
    }
}
