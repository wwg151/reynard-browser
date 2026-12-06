import UIKit

private enum PhoneToolbarPalette {
    static let accent = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.73, green: 0.69, blue: 1, alpha: 1)
            : UIColor(red: 0.32, green: 0.26, blue: 0.78, alpha: 1)
    }
    static var tile: UIColor { accent.withAlphaComponent(0.10) }
}

final class PhoneBrowserMenu: UIView {
    enum Action: CaseIterable {
        case addBookmark, bookmarks, history, downloads, share, find, reader, zoom, newTab, privateTab, settings

        var title: String {
            switch self {
            case .addBookmark: return NSLocalizedString("Add Bookmark", comment: "")
            case .bookmarks: return NSLocalizedString("Bookmarks", comment: "")
            case .history: return NSLocalizedString("History", comment: "")
            case .downloads: return NSLocalizedString("Downloads", comment: "")
            case .share: return NSLocalizedString("Share", comment: "")
            case .find: return NSLocalizedString("Find in Page", comment: "")
            case .reader: return NSLocalizedString("Phone Menu Reader", comment: "Short phone menu label")
            case .zoom: return NSLocalizedString("Page Zoom", comment: "")
            case .newTab: return NSLocalizedString("New Tab", comment: "")
            case .privateTab: return NSLocalizedString("New Private Tab", comment: "")
            case .settings: return NSLocalizedString("Settings", comment: "")
            }
        }

        var symbol: String {
            switch self {
            case .addBookmark: return "bookmark"
            case .bookmarks: return "book"
            case .history: return "clock"
            case .downloads: return "arrow.down.circle"
            case .share: return "square.and.arrow.up"
            case .find: return "magnifyingglass"
            case .reader: return "doc.text"
            case .zoom: return "textformat.size"
            case .newTab: return "plus.square"
            case .privateTab: return "eye.slash"
            case .settings: return "gearshape"
            }
        }
    }

    var onAction: ((Action) -> Void)?
    var onDismiss: (() -> Void)?
    private let panel = UIView()
    private let scrim = UIControl()
    private let close = UIButton(type: .system)
    private let heading = UILabel()
    private var tiles: [Action: PhoneMenuButton] = [:]

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        accessibilityViewIsModal = true
        scrim.backgroundColor = UIColor.black.withAlphaComponent(0.31)
        scrim.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        panel.backgroundColor = .systemBackground
        panel.layer.cornerRadius = 18
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.clipsToBounds = true
        heading.text = NSLocalizedString("Browser Tools", comment: "Phone browser menu title")
        heading.font = .preferredFont(forTextStyle: .headline)
        heading.adjustsFontForContentSizeCategory = true
        heading.accessibilityTraits.insert(.header)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = .secondaryLabel
        close.accessibilityLabel = NSLocalizedString("Close Browser Menu", comment: "Phone browser menu close button")
        close.addTarget(self, action: #selector(dismiss), for: .touchUpInside)

        let scroll = UIScrollView()
        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 6
        let actionRows: [[Action]] = [
            [.addBookmark, .bookmarks, .history, .downloads],
            [.share, .find, .reader, .zoom],
            [.newTab, .privateTab, .settings],
        ]
        for actions in actionRows {
            let row = UIStackView()
            row.spacing = 6
            row.distribution = .fillEqually
            for action in actions {
                let tile = PhoneMenuButton(title: action.title, symbol: action.symbol, isTile: true)
                tile.onTap = { [weak self] in self?.onAction?(action) }
                row.addArrangedSubview(tile)
                tiles[action] = tile
            }
            rows.addArrangedSubview(row)
        }

        let views: [UIView] = [scrim, panel, scroll, rows, heading, close]
        views.forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(scrim)
        addSubview(panel)
        panel.addSubview(heading)
        panel.addSubview(close)
        panel.addSubview(scroll)
        scroll.addSubview(rows)
        let fitRows = scroll.heightAnchor.constraint(equalTo: rows.heightAnchor)
        fitRows.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scrim.topAnchor.constraint(equalTo: topAnchor), scrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor), scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.leadingAnchor.constraint(equalTo: leadingAnchor), panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor), panel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 4),
            heading.leadingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            heading.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            heading.trailingAnchor.constraint(lessThanOrEqualTo: close.leadingAnchor, constant: -8),
            close.topAnchor.constraint(equalTo: panel.topAnchor), close.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            close.heightAnchor.constraint(greaterThanOrEqualTo: heading.heightAnchor, constant: 8),
            close.widthAnchor.constraint(equalToConstant: 44), close.trailingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.trailingAnchor, constant: -8),
            scroll.topAnchor.constraint(equalTo: close.bottomAnchor), scroll.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -8),
            scroll.leadingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor), fitRows,
        ])
        updateNavigation(canShare: false)
        updatePageActions(canUsePageTools: false, canShowReader: false, isBookmarked: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setOpen(_ open: Bool) {
        guard isHidden == open else { return }
        isHidden = !open
        if open { UIAccessibility.post(notification: .screenChanged, argument: heading) }
    }

    func updateNavigation(canShare: Bool) { tiles[.share]?.isEnabled = canShare }

    func updatePageActions(canUsePageTools: Bool, canShowReader: Bool, isBookmarked: Bool) {
        for action: Action in [.addBookmark, .find, .zoom] { tiles[action]?.isEnabled = canUsePageTools }
        tiles[.reader]?.isEnabled = canShowReader
        tiles[.addBookmark]?.setSymbol(isBookmarked ? "bookmark.fill" : "bookmark")
    }

    @objc private func dismiss() { onDismiss?() }
    override func accessibilityPerformEscape() -> Bool { dismiss(); return true }
}

final class PhoneMenuButton: UIControl {
    var onTap: (() -> Void)?
    private let icon = UIImageView()
    private let label = UILabel()
    private let badge = UILabel()
    private let glyph = UIView()
    private let isTile: Bool

    init(title: String, symbol: String, isTile: Bool = false) {
        self.isTile = isTile
        super.init(frame: .zero)
        layer.cornerRadius = 9
        isAccessibilityElement = true
        accessibilityTraits = .button
        icon.contentMode = .scaleAspectFit
        label.font = .preferredFont(forTextStyle: .caption2)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.numberOfLines = isTile ? 2 : 1
        label.adjustsFontSizeToFitWidth = !isTile
        label.minimumScaleFactor = 0.7
        badge.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        badge.textAlignment = .center
        badge.isHidden = true
        glyph.addSubview(icon)
        glyph.addSubview(badge)
        let stack = UIStackView(arrangedSubviews: [glyph, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 3
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        let views: [UIView] = [stack, icon, badge]
        views.forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        let minimumHeight = heightAnchor.constraint(greaterThanOrEqualToConstant: isTile ? 62 : 44)
        minimumHeight.priority = UILayoutPriority(999)
        let snugHeight = heightAnchor.constraint(equalTo: stack.heightAnchor, constant: 8)
        snugHeight.priority = .defaultLow
        let stackTop = stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 3)
        stackTop.priority = .defaultHigh
        NSLayoutConstraint.activate([
            minimumHeight, snugHeight, stackTop, stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2), stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            glyph.widthAnchor.constraint(equalToConstant: 28), glyph.heightAnchor.constraint(equalToConstant: 24),
            icon.centerXAnchor.constraint(equalTo: glyph.centerXAnchor), icon.centerYAnchor.constraint(equalTo: glyph.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 23), icon.heightAnchor.constraint(equalToConstant: 23),
            badge.leadingAnchor.constraint(equalTo: glyph.leadingAnchor), badge.trailingAnchor.constraint(equalTo: glyph.trailingAnchor),
            badge.centerYAnchor.constraint(equalTo: glyph.centerYAnchor),
        ])
        setTitle(title)
        setSymbol(symbol)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        updateAppearance()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isEnabled: Bool { didSet { updateAppearance() } }
    override var isSelected: Bool { didSet { updateAppearance() } }
    override var isHighlighted: Bool { didSet { updateAppearance() } }

    func setTitle(_ title: String) { label.text = title; accessibilityLabel = title }
    func setSymbol(_ symbol: String) { icon.image = UIImage(systemName: symbol) }

    func setCount(_ count: Int) {
        badge.isHidden = false
        badge.text = count > 99 ? "99+" : NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
        icon.isHidden = true
        glyph.layer.cornerRadius = 4
        glyph.layer.borderWidth = 1
        glyph.layer.borderColor = UIColor.secondaryLabel.resolvedColor(with: traitCollection).cgColor
        accessibilityValue = NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if !badge.isHidden { glyph.layer.borderColor = UIColor.secondaryLabel.resolvedColor(with: traitCollection).cgColor }
    }

    private func updateAppearance() {
        accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        icon.tintColor = isSelected || isTile ? PhoneToolbarPalette.accent : .label
        label.textColor = .label
        badge.textColor = .label
        backgroundColor = isSelected || isTile ? PhoneToolbarPalette.tile : .clear
        alpha = !isEnabled ? 0.40 : isHighlighted ? 0.65 : 1
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled, let onTap else { return false }
        onTap()
        return true
    }

    @objc private func tapped() { onTap?() }
}
