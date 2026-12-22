//
//  BrowserViewController+Presentation.swift
//  Reynard
//
//  Created by Minh Ton on 16/6/26.
//

import UIKit

extension BrowserViewController {
    func presentShareSheet(
        items: [Any],
        sourceView: UIView,
        sourceRect: CGRect,
        applicationActivities: [UIActivity]? = nil,
        onActivityPerformed: ((UIActivity.ActivityType) -> Void)? = nil,
        completion: ((Bool, Error?) -> Void)? = nil
    ) {
        guard !items.isEmpty else {
            return
        }
        
        let activityController = UIActivityViewController(
            activityItems: items,
            applicationActivities: applicationActivities
        )
        if let popover = activityController.popoverPresentationController {
            popover.sourceView = sourceView
            popover.sourceRect = sourceRect
        }
        
        if onActivityPerformed != nil || completion != nil {
            activityController.completionWithItemsHandler = { activityType, completed, _, error in
                if completed,
                   let activityType {
                    onActivityPerformed?(activityType)
                }
                
                completion?(completed, error)
            }
        }
        
        present(activityController, animated: true)
    }
    
    func presentContentModal(
        _ rootViewController: UIViewController,
        presentationStyle: UIModalPresentationStyle = .pageSheet
    ) {
        let navigationController = ContentModalNavigationController(
            rootViewController: rootViewController
        ) { [weak self] in
            self?.requestContentKeyboardFocus()
        }
        
        navigationController.modalPresentationStyle = presentationStyle
        present(navigationController, animated: true)
    }
    
    func presentLibrary(
        initialSection: LibrarySection = .bookmarks,
        startsEditingBookmarks: Bool = false
    ) {
        if browserLayout.interfaceIdiom == .pad,
           browserLayout.chromeMode == .pad {
            sidebarCoordinator.showSection(
                initialSection,
                startsEditingBookmarks: startsEditingBookmarks
            )
            return
        }
        
        if browserLayout.interfaceIdiom == .phone {
            let section = accessiblePhoneLibrarySection(initialSection)
            presentContentModal(
                makePhoneLibraryPage(section, startsEditingBookmarks: startsEditingBookmarks),
                presentationStyle: phoneLibraryPresentationStyle(for: section)
            )
            return
        }

        let libraryController = LibraryViewController(
            initialSection: initialSection,
            isPrivateMode: tabManager.selectedTab?.isPrivate == true,
            startsEditingBookmarks: startsEditingBookmarks,
            onClose: { [weak self] in
                self?.dismiss(animated: true)
            }
        )
        presentContentModal(libraryController)
    }
    
    func toggleLibrary(section: LibrarySection) {
        if browserLayout.interfaceIdiom == .pad,
           browserLayout.chromeMode == .pad {
            (splitViewController as? SidebarViewController)?.toggleSection(section)
            return
        }
        
        if browserLayout.interfaceIdiom == .phone {
            guard let navigation = presentedViewController as? ContentModalNavigationController,
                  let root = navigation.viewControllers.first,
                  let currentSection = phoneLibrarySection(for: root) else {
                presentLibrary(initialSection: section)
                return
            }
            let target = accessiblePhoneLibrarySection(section)
            guard target == section else { return }
            if target == currentSection {
                dismiss(animated: true)
            } else if phoneLibraryPresentationStyle(for: target) != phoneLibraryPresentationStyle(for: currentSection) {
                dismiss(animated: false) { [weak self] in
                    self?.presentLibrary(initialSection: target)
                }
            } else {
                navigation.setViewControllers([makePhoneLibraryPage(target)], animated: false)
            }
            return
        }

        guard let navigationController = presentedViewController as? ContentModalNavigationController,
              let libraryController = navigationController.viewControllers.first as? LibraryViewController else {
            presentLibrary(initialSection: section)
            return
        }
        
        libraryController.toggleSection(section)
    }
    
    private func phoneLibraryPresentationStyle(for section: LibrarySection) -> UIModalPresentationStyle {
        section == .settings ? .pageSheet : .fullScreen
    }

    private func accessiblePhoneLibrarySection(_ section: LibrarySection) -> LibrarySection {
        section == .history && tabManager.selectedTab?.isPrivate == true ? .bookmarks : section
    }

    private func phoneLibrarySection(for controller: UIViewController) -> LibrarySection? {
        switch controller {
        case is BookmarksViewController: return .bookmarks
        case is HistoryViewController: return .history
        case is DownloadsViewController: return .downloads
        case is SettingsViewController: return .settings
        default: return nil
        }
    }

    private func makePhoneLibraryPage(_ section: LibrarySection, startsEditingBookmarks: Bool = false) -> UIViewController {
        let controller: UIViewController
        switch section {
        case .bookmarks: controller = BookmarksViewController(startsEditing: startsEditingBookmarks)
        case .history: controller = HistoryViewController()
        case .downloads: controller = DownloadsViewController(showsDownloadModes: true)
        case .settings: controller = SettingsViewController()
        }
        controller.title = section == .downloads ? NSLocalizedString("Download Manager", comment: "") : section.title
        let closeButton: UIBarButtonItem
        if phoneLibraryPresentationStyle(for: section) == .fullScreen {
            controller.navigationItem.largeTitleDisplayMode = .never
            closeButton = UIBarButtonItem(
                title: NSLocalizedString("Done", comment: ""),
                style: .done,
                target: self,
                action: #selector(closePhoneLibrary)
            )
        } else if #available(iOS 26.0, *) {
            closeButton = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closePhoneLibrary))
        } else {
            closeButton = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closePhoneLibrary))
        }
        controller.navigationItem.rightBarButtonItem = closeButton
        return controller
    }

    @objc private func closePhoneLibrary() {
        dismiss(animated: true)
    }

    func presentWebsiteSettings() {
        guard let selectedTab = tabManager.selectedTab,
              let urlString = selectedTab.url?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: urlString),
              let settingsController = SiteSettingsViewController(
                url: url,
                session: selectedTab.session,
                trackingProtection: sessionManager.trackingProtection
              ) else {
            return
        }
        
        presentContentModal(settingsController)
    }
    
    var bookmarkablePageURL: URL? {
        guard let tab = tabManager.selectedTab,
              !tab.showsHomepage,
              tab.state.loadError == nil,
              tab.state.displayState == .committed,
              let url = tab.shareableURL,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    func presentBookmarkEditor(addToHomepage: Bool) {
        guard let selectedTab = tabManager.selectedTab, let url = bookmarkablePageURL else {
            return
        }
        
        let pageTitle = selectedTab.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = pageTitle.isEmpty ? (url.host ?? url.absoluteString) : pageTitle
        let bookmarkController: EditBookmarkViewController
        if addToHomepage {
            if BookmarkStore.shared.addBookmark(title: title, url: url, addToHomepage: true) == nil {
                let alert = UIAlertController(title: NSLocalizedString("Couldn’t Add to Homepage", comment: ""), message: nil, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default))
                present(alert, animated: true)
            }
            return
        } else if let bookmark = BookmarkStore.shared.bookmark(savedFor: url) {
            bookmarkController = EditBookmarkViewController(bookmark: bookmark)
        } else {
            bookmarkController = EditBookmarkViewController(title: title, url: url)
        }
        
        presentContentModal(bookmarkController)
    }
    
    func presentOutdatedVersionAlertIfNeeded() {
        guard BrowserUpdates.shared.needsOutdatedVersionAlert,
              let window = view.window else {
            return
        }
        
        BrowserUpdates.shared.needsOutdatedVersionAlert = false
        let cancelButton = AlertPresenter.Button(title: NSLocalizedString("Cancel", comment: ""), style: .cancel)
        
        guard !BrowserUpdates.shared.isUnsupported else {
            AlertPresenter.show(
                title: NSLocalizedString("No Longer Supported", comment: ""),
                message: NSLocalizedString("This version of Reynard Browser will not receive further updates. Some websites and features may stop working.", comment: ""),
                in: window,
                buttons: [cancelButton]
            )
            return
        }
        
        AlertPresenter.show(
            title: NSLocalizedString("Update Reynard Browser", comment: ""),
            message: NSLocalizedString("This version is out of date. Update to get the latest features, improvements, and fixes.", comment: ""),
            in: window,
            buttons: [
                cancelButton,
                AlertPresenter.Button(title: NSLocalizedString("Open Settings", comment: "")) { [weak self] in
                    self?.openSettingsFromOutdatedVersionAlert()
                },
            ]
        )
    }
    
    private func openSettingsFromOutdatedVersionAlert() {
        guard presentedViewController != nil else {
            openSettingsFromHomepage()
            return
        }
        
        dismiss(animated: true) { [weak self] in
            self?.openSettingsFromHomepage()
        }
    }
}
