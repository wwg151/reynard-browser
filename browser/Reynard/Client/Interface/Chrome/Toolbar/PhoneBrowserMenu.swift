import UIKit

private enum PhoneToolbarPalette {
    static let accent = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.73, green: 0.69, blue: 1, alpha: 1)
            : UIColor(red: 0.32, green: 0.26, blue: 0.78, alpha: 1)
    }
    static var tile: UIColor { accent.withAlphaComponent(0.10) }
}

final class PhoneBrowserMenu: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    enum Action: CaseIterable {
        case addBookmark, bookmarks, history, websiteMode, addToHomepage, downloads, theme, refresh
        case share, fullscreen, noImages, find, reader, zoom, translate, settings

        var title: String {
            switch self {
            case .addBookmark: return NSLocalizedString("Add Bookmark", comment: "")
            case .bookmarks: return NSLocalizedString("Bookmarks", comment: "")
            case .history: return NSLocalizedString("History", comment: "")
            case .websiteMode: return NSLocalizedString("Mobile Site Mode", comment: "Phone menu")
            case .addToHomepage: return NSLocalizedString("Add to Homepage", comment: "Phone menu")
            case .downloads: return NSLocalizedString("Download Manager", comment: "Phone menu")
            case .theme: return NSLocalizedString("Theme Mode", comment: "Phone menu")
            case .refresh: return NSLocalizedString("Refresh Page", comment: "Phone menu")
            case .share: return NSLocalizedString("Share", comment: "")
            case .fullscreen: return NSLocalizedString("Full Screen Mode", comment: "Phone menu")
            case .noImages: return NSLocalizedString("No Images Mode", comment: "Phone menu")
            case .find: return NSLocalizedString("Find in Page", comment: "")
            case .reader: return NSLocalizedString("Phone Menu Reader", comment: "Short phone menu label")
            case .zoom: return NSLocalizedString("Page Zoom", comment: "")
            case .translate: return NSLocalizedString("Translate Page", comment: "Phone menu")
            case .settings: return NSLocalizedString("Settings", comment: "")
            }
        }

        var symbol: String {
            switch self {
            case .addBookmark: return "bookmark"
            case .bookmarks: return "book"
            case .history: return "clock"
            case .websiteMode: return "iphone"
            case .addToHomepage: return "house"
            case .downloads: return "arrow.down.circle"
            case .theme: return "circle.lefthalf.fill"
            case .refresh: return "arrow.clockwise"
            case .share: return "square.and.arrow.up"
            case .fullscreen: return "arrow.up.left.and.arrow.down.right"
            case .noImages: return "photo"
            case .find: return "magnifyingglass"
            case .reader: return "doc.text"
            case .zoom: return "textformat.size"
            case .translate: return "globe"
            case .settings: return "gearshape"
            }
        }
    }

    var onAction: ((Action) -> Void)?
    var onDismiss: (() -> Void)?
    private let panel = UIView()
    private let scrim = UIControl()
    private let close = UIButton(type: .system)
    private let pager = UIScrollView()
    private let pageControl = UIPageControl()
    private var pageWidth: CGFloat = 0
    private var tiles: [Action: PhoneMenuButton] = [:]

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        clipsToBounds = true
        accessibilityViewIsModal = true
        scrim.backgroundColor = UIColor.black.withAlphaComponent(0.31)
        scrim.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        panel.backgroundColor = .systemBackground
        panel.layer.cornerRadius = 18
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.clipsToBounds = true
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.contentInsetAdjustmentBehavior = .never
        pager.isDirectionalLockEnabled = true
        pager.delegate = self

        let pages = UIStackView()
        pages.semanticContentAttribute = .forceLeftToRight
        pager.addSubview(pages)
        let actions = Action.allCases
        let columns = 4
        let rowsPerPage = 2
        let slotsPerPage = columns * rowsPerPage
        pageControl.numberOfPages = (actions.count + slotsPerPage - 1) / slotsPerPage
        pageControl.hidesForSinglePage = true
        pageControl.currentPageIndicatorTintColor = PhoneToolbarPalette.accent
        pageControl.pageIndicatorTintColor = .tertiaryLabel
        pageControl.accessibilityLabel = NSLocalizedString("Browser Tools", comment: "Phone browser menu title")
        pageControl.addTarget(self, action: #selector(selectPage), for: .valueChanged)
        if #available(iOS 14.0, *) { pageControl.allowsContinuousInteraction = false }

        for pageIndex in 0..<pageControl.numberOfPages {
            let page = UIView()
            let rows = UIStackView()
            rows.axis = .vertical
            rows.distribution = .fillEqually
            rows.spacing = 6
            rows.translatesAutoresizingMaskIntoConstraints = false
            pages.addArrangedSubview(page)
            page.addSubview(rows)
            NSLayoutConstraint.activate([
                page.widthAnchor.constraint(equalTo: pager.frameLayoutGuide.widthAnchor),
                rows.topAnchor.constraint(equalTo: page.topAnchor),
                rows.bottomAnchor.constraint(equalTo: page.bottomAnchor),
                rows.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 12),
                rows.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -12),
            ])
            for rowIndex in 0..<rowsPerPage {
                let row = UIStackView()
                row.spacing = 6
                row.distribution = .fillEqually
                rows.addArrangedSubview(row)
                for column in 0..<columns {
                    let index = pageIndex * slotsPerPage + rowIndex * columns + column
                    guard index < actions.count else {
                        row.addArrangedSubview(UIView())
                        continue
                    }
                    let action = actions[index]
                    let tile = PhoneMenuButton(title: action.title, symbol: action.symbol, isTile: true)
                    tile.onTap = { [weak self] in self?.onAction?(action) }
                    row.addArrangedSubview(tile)
                    tiles[action] = tile
                }
            }
        }

        close.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        close.tintColor = .secondaryLabel
        close.accessibilityLabel = NSLocalizedString("Close Browser Menu", comment: "Phone browser menu close button")
        close.addTarget(self, action: #selector(dismiss), for: .touchUpInside)

        let collapsePan = UIPanGestureRecognizer(target: self, action: #selector(handleCollapsePan(_:)))
        collapsePan.maximumNumberOfTouches = 1
        collapsePan.delegate = self
        panel.addGestureRecognizer(collapsePan)
        pager.panGestureRecognizer.require(toFail: collapsePan)

        let views: [UIView] = [scrim, panel, pager, pages, pageControl, close]
        views.forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(scrim)
        addSubview(panel)
        panel.addSubview(pager)
        panel.addSubview(pageControl)
        panel.addSubview(close)
        let preferredGridHeight = pager.heightAnchor.constraint(equalToConstant: 142)
        preferredGridHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scrim.topAnchor.constraint(equalTo: topAnchor), scrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor), scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.leadingAnchor.constraint(equalTo: leadingAnchor), panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor), panel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            pager.topAnchor.constraint(equalTo: panel.topAnchor, constant: 8),
            pager.leadingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.trailingAnchor),
            pages.topAnchor.constraint(equalTo: pager.contentLayoutGuide.topAnchor),
            pages.bottomAnchor.constraint(equalTo: pager.contentLayoutGuide.bottomAnchor),
            pages.leadingAnchor.constraint(equalTo: pager.contentLayoutGuide.leadingAnchor),
            pages.trailingAnchor.constraint(equalTo: pager.contentLayoutGuide.trailingAnchor),
            pages.heightAnchor.constraint(equalTo: pager.frameLayoutGuide.heightAnchor),
            preferredGridHeight,
            pageControl.topAnchor.constraint(equalTo: pager.bottomAnchor),
            pageControl.centerXAnchor.constraint(equalTo: pager.centerXAnchor),
            pageControl.heightAnchor.constraint(equalToConstant: 26),
            close.topAnchor.constraint(equalTo: pageControl.bottomAnchor),
            close.leadingAnchor.constraint(equalTo: pager.leadingAnchor),
            close.trailingAnchor.constraint(equalTo: pager.trailingAnchor),
            close.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            close.heightAnchor.constraint(equalToConstant: 44),
        ])
        tiles[.translate]?.isEnabled = false
        tiles[.translate]?.accessibilityHint = NSLocalizedString("Translation Not Available", comment: "Disabled phone menu item")
        updateNavigation(canShare: false)
        updateBookmarkAvailability(false)
        updatePageActions(canUsePageTools: false, canShowReader: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setOpen(_ open: Bool) {
        guard isHidden == open else { return }
        isHidden = !open
        restorePanelPosition(animated: false)
        if open {
            pageControl.currentPage = 0
            pager.setContentOffset(.zero, animated: false)
            UIAccessibility.post(notification: .screenChanged, argument: tiles[.addBookmark])
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = pager.bounds.width
        guard width > 0, width != pageWidth else { return }
        pageWidth = width
        selectPage()
    }

    @objc private func selectPage() {
        let offset = CGFloat(pageControl.currentPage) * pager.bounds.width
        pager.setContentOffset(CGPoint(x: offset, y: 0), animated: false)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0, width == pageWidth else { return }
        let page = Int((scrollView.contentOffset.x / width).rounded())
        pageControl.currentPage = min(max(0, page), pageControl.numberOfPages - 1)
    }

    func updateNavigation(canShare: Bool) { tiles[.share]?.isEnabled = canShare }

    func updateBookmarkAvailability(_ canBookmark: Bool) {
        tiles[.addBookmark]?.isEnabled = canBookmark
        tiles[.addToHomepage]?.isEnabled = canBookmark
    }

    func updatePageActions(canUsePageTools: Bool, canShowReader: Bool) {
        for action: Action in [.refresh, .fullscreen, .find, .zoom] {
            tiles[action]?.isEnabled = canUsePageTools
        }
        tiles[.reader]?.isEnabled = canShowReader
    }

    func setPageBookmarked(_ isBookmarked: Bool) {
        tiles[.addBookmark]?.setSymbol(isBookmarked ? "bookmark.fill" : "bookmark")
    }

    func updateModes(isDesktop: Bool?, isDark: Bool, blocksImages: Bool) {
        let website = tiles[.websiteMode]
        website?.isEnabled = isDesktop != nil
        website?.setSymbol(isDesktop == true ? "desktopcomputer" : "iphone")
        website?.setTitle(isDesktop == true
            ? NSLocalizedString("Desktop Site Mode", comment: "Phone menu")
            : NSLocalizedString("Mobile Site Mode", comment: "Phone menu"))
        tiles[.theme]?.setSymbol(isDark ? "moon.fill" : "sun.max")
        tiles[.theme]?.accessibilityValue = isDark
            ? NSLocalizedString("Dark", comment: "Appearance mode")
            : NSLocalizedString("Light", comment: "Appearance mode")
        tiles[.noImages]?.setSymbol(blocksImages ? "eye.slash" : "photo")
        tiles[.noImages]?.isSelected = blocksImages
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: self)
        return velocity.y > abs(velocity.x) * 1.25
    }

    @objc private func handleCollapsePan(_ pan: UIPanGestureRecognizer) {
        guard !isHidden else { return }
        let distance = max(0, pan.translation(in: self).y)
        switch pan.state {
        case .changed:
            panel.transform = CGAffineTransform(translationX: 0, y: distance)
            scrim.alpha = 1 - min(1, distance / max(1, panel.bounds.height))
        case .ended:
            if distance >= 48 || (distance >= 12 && pan.velocity(in: self).y > 550) {
                dismiss()
            } else {
                restorePanelPosition(animated: true)
            }
        case .cancelled, .failed:
            restorePanelPosition(animated: true)
        default:
            break
        }
    }

    private func restorePanelPosition(animated: Bool) {
        let reset = {
            self.panel.transform = .identity
            self.scrim.alpha = 1
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState], animations: reset)
        } else {
            panel.layer.removeAllAnimations()
            scrim.layer.removeAllAnimations()
            reset()
        }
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
        let stack = UIStackView(arrangedSubviews: isTile ? [glyph, label] : [glyph])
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
    func setSymbol(_ symbol: String) {
        if !isTile && symbol == "line.3.horizontal" {
            icon.image = Self.menuGlyph
        } else {
            icon.image = UIImage(systemName: symbol)
        }
    }

    private static let menuGlyph = UIGraphicsImageRenderer(size: CGSize(width: 23, height: 23)).image { context in
        let cg = context.cgContext
        cg.setStrokeColor(UIColor.black.cgColor)
        cg.setLineWidth(1.6)
        cg.setLineCap(.round)
        let lineCenters: [CGFloat] = [3.5, 11.5, 19.5]
        for y in lineCenters {
            cg.move(to: CGPoint(x: 3.5, y: y))
            cg.addLine(to: CGPoint(x: 19.5, y: y))
        }
        cg.strokePath()
    }.withRenderingMode(.alwaysTemplate)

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
