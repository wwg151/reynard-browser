//
//  UpdatesSettingsSection.swift
//  Reynard
//
//  Created by Minh Ton on 18/6/26.
//

import UIKit

final class UpdatesSettingsSection {
    private enum UX {
        static let releaseNotesHeightRatio: CGFloat = 0.55
        static let maximumReleaseNotesHeight: CGFloat = 320
    }
    
    enum Row: CaseIterable {
        case releaseNotes
        case updateNow
    }
    
    var rowCount: Int { Row.allCases.count }
    
    var installedThroughTrollStore: Bool {
        let trollStoreMarkerPath = Bundle.main.bundlePath + "/../_TrollStore"
        return access(trollStoreMarkerPath, F_OK) == 0
    }
    
    var isJailbreakBuild: Bool {
        let markerPath = Bundle.main.bundlePath + "/jb_ptrace_jit"
        return access(markerPath, F_OK) == 0
    }
    
    private var activeUpdateTask: URLSessionDownloadTask?
    private var updateProgressObservation: NSKeyValueObservation?
    
    func rowHeight(at index: Int, in tableView: UITableView) -> CGFloat {
        let rows = Row.allCases
        guard rows.indices.contains(index) else {
            return UITableView.automaticDimension
        }
        
        switch rows[index] {
        case .releaseNotes:
            return min(
                tableView.bounds.height * UX.releaseNotesHeightRatio,
                UX.maximumReleaseNotesHeight
            )
        case .updateNow:
            return UITableView.automaticDimension
        }
    }
    
    func cell(at index: Int, allowUpdate: Bool, tintColor: UIColor?) -> UITableViewCell {
        let rows = Row.allCases
        guard rows.indices.contains(index) else {
            return UITableViewCell()
        }
        
        switch rows[index] {
        case .releaseNotes:
            return UpdateReleaseNotesCell()
        case .updateNow:
            let title = canInstallUpdate(allowUpdate: allowUpdate)
                ? NSLocalizedString("Update Now", comment: "")
                : NSLocalizedString("Download", comment: "")
            let cell = SettingsViewUtils.actionCell(title: title, tintColor: tintColor)
            cell.textLabel?.textAlignment = .center
            return cell
        }
    }
    
    func trollStoreFooterView() -> UIView {
        return footerView(text: NSLocalizedString("Make sure TrollStore's URL Scheme is enabled.", comment: ""))
    }
    
    func unsupportedUpdatesFooterView() -> UIView {
        return footerView(
            text: NSLocalizedString("This build does not support in-app updates. Visit the project's Releases page to download the latest version of the app.", comment: "")
        )
    }
    
    private func footerView(text: String) -> UIView {
        let footerView = UITableViewHeaderFooterView(reuseIdentifier: nil)
        footerView.contentView.preservesSuperviewLayoutMargins = true
        
        let footerLabel = UILabel()
        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.numberOfLines = 0
        footerLabel.font = UIFont.preferredFont(forTextStyle: .footnote)
        footerLabel.adjustsFontForContentSizeCategory = true
        footerLabel.textColor = .secondaryLabel
        footerLabel.text = text
        
        footerView.contentView.addSubview(footerLabel)
        NSLayoutConstraint.activate([
            footerLabel.leadingAnchor.constraint(equalTo: footerView.contentView.layoutMarginsGuide.leadingAnchor),
            footerLabel.trailingAnchor.constraint(equalTo: footerView.contentView.layoutMarginsGuide.trailingAnchor),
            footerLabel.topAnchor.constraint(equalTo: footerView.contentView.layoutMarginsGuide.topAnchor),
            footerLabel.bottomAnchor.constraint(equalTo: footerView.contentView.layoutMarginsGuide.bottomAnchor),
        ])
        
        return footerView
    }
    
    func selectRow(at index: Int, allowUpdate: Bool, from viewController: UIViewController) {
        let rows = Row.allCases
        guard rows.indices.contains(index), rows[index] == .updateNow,
              let release = BrowserUpdates.shared.latestRelease else { return }
        guard allowUpdate, let asset = release.asset(named: updateAssetName) else {
            LibrarySharedUtils.openLinkInBrowser(release.pageURL.absoluteString, from: viewController)
            return
        }
        beginUpdate(release: release, asset: asset, from: viewController)
    }

    func canInstallUpdate(allowUpdate: Bool) -> Bool {
        allowUpdate && BrowserUpdates.shared.latestRelease?.asset(named: updateAssetName) != nil
    }

    private var updateAssetName: String {
        guard installedThroughTrollStore else { return "Reynard.ipa" }
        return isJailbreakBuild ? "Reynard-Jailbroken.ipa" : "Reynard-TrollStore.tipa"
    }

    private func beginUpdate(release: BrowserUpdates.Release, asset: BrowserUpdates.Release.Asset, from viewController: UIViewController) {
        let packageURL = release.downloadURL(for: asset)
        if installedThroughTrollStore {
            var components = URLComponents()
            components.scheme = "apple-magnifier"
            components.host = "install"
            components.queryItems = [URLQueryItem(name: "url", value: packageURL.absoluteString)]
            if let schemeURL = components.url, UIApplication.shared.canOpenURL(schemeURL) {
                UIApplication.shared.open(schemeURL)
            } else {
                LibrarySharedUtils.openLinkInBrowser(release.pageURL.absoluteString, from: viewController)
            }
        } else {
            downloadUpdate(
                from: packageURL,
                fileName: asset.name,
                expectedSize: asset.size > 0 ? asset.size : nil,
                message: NSLocalizedString("When the download finishes, choose the app that you used to sideload Reynard in the share sheet to install the update.", comment: ""),
                viewController: viewController
            )
        }
    }
    
    private func downloadUpdate(
        from url: URL,
        fileName: String,
        expectedSize: Int?,
        message: String,
        viewController: UIViewController
    ) {
        guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        
        let destinationURL = documentsURL.appendingPathComponent(fileName)
        if isDownloadedUpdateCurrent(at: destinationURL, expectedSize: expectedSize) {
            shareDownloadedUpdate(at: destinationURL, from: viewController)
            return
        }
        
        let alert = UIAlertController(title: NSLocalizedString("Downloading Update", comment: ""), message: message, preferredStyle: .alert)
        let progressView = UIProgressView(progressViewStyle: .default)
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.progress = 0
        
        let session = URLSession(configuration: .default)
        let task = session.downloadTask(with: url) { [weak self, weak viewController, weak alert] location, _, error in
            DispatchQueue.main.async {
                guard let self,
                      let viewController,
                      let alert else {
                    return
                }
                
                self.updateProgressObservation = nil
                self.activeUpdateTask = nil
                
                if let error {
                    let nsError = error as NSError
                    guard nsError.domain != NSURLErrorDomain || nsError.code != NSURLErrorCancelled else {
                        return
                    }
                    
                    SettingsViewUtils.dismissPresentedAlert(alert, from: viewController) {
                        AlertPresenter.show(title: NSLocalizedString("Download Failed", comment: ""), message: error.localizedDescription, in: viewController.view.window)
                    }
                    return
                }
                
                guard let location else {
                    return
                }
                
                try? FileManager.default.removeItem(at: destinationURL)
                try? FileManager.default.moveItem(at: location, to: destinationURL)
                SettingsViewUtils.dismissPresentedAlert(alert, from: viewController) {
                    self.shareDownloadedUpdate(at: destinationURL, from: viewController)
                }
            }
        }
        activeUpdateTask = task
        
        alert.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel) { [weak self] _ in
            self?.activeUpdateTask?.cancel()
            self?.activeUpdateTask = nil
            self?.updateProgressObservation = nil
        })
        
        viewController.present(alert, animated: true) { [weak self, weak task, progressView] in
            guard let self,
                  let task else {
                return
            }
            
            SettingsViewUtils.addProgressView(progressView, to: alert)
            self.updateProgressObservation = task.progress.observe(\.fractionCompleted, options: [.new]) { [weak progressView] progress, _ in
                DispatchQueue.main.async {
                    progressView?.setProgress(Float(progress.fractionCompleted), animated: true)
                }
            }
            task.resume()
        }
    }
    
    private func isDownloadedUpdateCurrent(at updateFileURL: URL, expectedSize: Int?) -> Bool {
        guard FileManager.default.fileExists(atPath: updateFileURL.path),
              let expectedSize,
              let attributes = try? FileManager.default.attributesOfItem(atPath: updateFileURL.path),
              let cachedSize = attributes[.size] as? NSNumber else {
            return false
        }
        
        return cachedSize.int64Value == Int64(expectedSize)
    }
    
    private func shareDownloadedUpdate(at updateFileURL: URL, from viewController: UIViewController) {
        let activityController = UIActivityViewController(activityItems: [updateFileURL], applicationActivities: nil)
        if let popover = activityController.popoverPresentationController {
            popover.sourceView = viewController.view
            popover.sourceRect = CGRect(
                x: viewController.view.bounds.midX,
                y: viewController.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }
        viewController.present(activityController, animated: true)
    }
}
