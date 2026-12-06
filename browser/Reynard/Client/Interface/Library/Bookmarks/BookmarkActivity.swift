//
//  BookmarkActivity.swift
//  Reynard
//
//  Created by Minh Ton on 22/9/26.
//

import UIKit

@MainActor
final class BookmarkActivity: UIActivity {
    static let identifier = UIActivity.ActivityType("com.minh-ton.Reynard.BookmarkActivity")
    private let url: URL
    
    init(url: URL) {
        self.url = url
        super.init()
    }
    
    override class var activityCategory: UIActivity.Category { .action }
    override var activityType: UIActivity.ActivityType? { Self.identifier }
    override var activityTitle: String? {
        BookmarkStore.shared.bookmark(savedFor: url) == nil
        ? NSLocalizedString("Add Bookmark", comment: "")
        : NSLocalizedString("Edit Bookmark", comment: "")
    }
    override var activityImage: UIImage? { UIImage(named: "reynard.book") }
    
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool {
        return url.host != nil
    }
    
    override func perform() {
        activityDidFinish(true)
    }
}

@MainActor
final class AddToHomepageActivity: UIActivity {
    static let identifier = UIActivity.ActivityType("com.minh-ton.Reynard.AddToHomepageActivity")
    private let url: URL
    
    init(url: URL) {
        self.url = url
        super.init()
    }
    
    override class var activityCategory: UIActivity.Category { .action }
    override var activityType: UIActivity.ActivityType? { Self.identifier }
    override var activityTitle: String? { NSLocalizedString("Add to Homepage", comment: "") }
    override var activityImage: UIImage? { UIImage(named: "reynard.star") }
    
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool {
        return url.host != nil && !BookmarkStore.shared.isOnHomepage(url)
    }
    
    override func perform() {
        activityDidFinish(true)
    }
}
