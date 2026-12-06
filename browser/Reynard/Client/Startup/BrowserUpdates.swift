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
            guard tagName.hasPrefix("dev-") else { return nil }
            let sha = String(tagName.dropFirst(4))
            return sha.count == 40 && BrowserUpdates.isHexSHA(sha) ? sha : nil
        }

        var version: String { "dev-\(tagName.dropFirst(4).prefix(7))" }

        var pageURL: URL {
            BrowserUpdates.releasesURL.appendingPathComponent("tag").appendingPathComponent(tagName)
        }

        func asset(named name: String) -> Asset? {
            assets.first { $0.name == name && $0.state == "uploaded" && $0.size > 0 }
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

    private(set) var latestRelease: Release?
    var hasUpdate: Bool { latestRelease != nil }
    var cachedReleaseNotes: NSAttributedString?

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
            guard let release, let commit = release.commit,
                  release.asset(named: "Reynard-TrollStore.tipa") != nil else {
                self?.finish(.failed)
                return
            }
            if commit.hasPrefix(installed.lowercased()) {
                self?.finish(.upToDate)
                return
            }

            // A release can finish after a more recent build. Only offer descendants of the installed build.
            let comparisonURL = Self.apiURL.appendingPathComponent("compare")
                .appendingPathComponent("\(installed.lowercased())...\(commit)")
            Self.fetch(Comparison.self, from: comparisonURL) { [weak self] comparison in
                switch comparison?.status {
                case "ahead": self?.finish(.available, release: release)
                case "behind", "identical": self?.finish(.upToDate)
                default: self?.finish(.failed)
                }
            }
        }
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
}
