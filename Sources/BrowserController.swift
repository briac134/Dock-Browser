import Cocoa
import WebKit

/// Le navigateur lui-même : une WKWebView hors écran, sans fenêtre.
/// Elle vit dans une fenêtre invisible pour que WebKit fonctionne correctement
/// (rendu, snapshot, JavaScript).
final class BrowserController: NSObject, WKNavigationDelegate {

    private static let browserViewportDimension: CGFloat = 1024

    private let webView: WKWebView
    private let hiddenWindow: NSWindow

    var onSnapshotUpdated: ((NSImage, String) -> Void)?
    var onTitleUpdated: ((String) -> Void)?

    private var snapshotTimer: Timer?
    private var linksRefreshTimer: Timer?
    private var linksRefreshGeneration = 0
    private var snapshotInFlight = false
    private(set) var cachedVisibleLinks: [(title: String, href: String)] = []
    private(set) var cachedVisibleButtons: [(title: String, index: Int)] = []
    private(set) var cachedVisibleTextFields: [(title: String, index: Int)] = []

    var currentTitle: String { webView.title ?? "Sans titre" }
    var currentURL: URL? { webView.url }

    override init() {
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.allowsAirPlayForMediaPlayback = true

        // Square virtual viewport used for page rendering and Dock snapshots.
        let frame = NSRect(x: 0, y: 0,
                           width: Self.browserViewportDimension,
                           height: Self.browserViewportDimension)
        webView = WKWebView(frame: frame, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = nil

        // Fenêtre invisible qui héberge la WebView (requis pour le rendu)
        hiddenWindow = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        hiddenWindow.alphaValue = 0
        hiddenWindow.ignoresMouseEvents = true
        hiddenWindow.isReleasedWhenClosed = false
        hiddenWindow.contentView = webView

        super.init()

        webView.navigationDelegate = self
        hiddenWindow.orderBack(nil) // visible pour WebKit, mais alpha 0

        // Refresh at video-like cadence; overlapping WebKit snapshots are skipped.
        snapshotTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            self?.refreshSnapshot()
        }
        // Menu scans are deliberately slower than the tile refresh.
        linksRefreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshVisibleDockItems()
        }
    }

    // MARK: - Navigation

    func load(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        webView.load(URLRequest(url: url))
    }

    /// Entrée = lien ou recherche
    func navigate(input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let url = Self.asURL(trimmed) {
            webView.load(URLRequest(url: url))
        } else {
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            let query = trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? trimmed
            if let search = URL(string: "https://duckduckgo.com/?q=\(query)") {
                webView.load(URLRequest(url: search))
            }
        }
    }

    func reload() { webView.reload() }
    func goBack() { if webView.canGoBack { webView.goBack() } }
    func goForward() { if webView.canGoForward { webView.goForward() } }

    func goToTop() {
        webView.evaluateJavaScript("window.scrollTo({top: 0, behavior: 'smooth'})", completionHandler: nil)
    }
    func scrollUp() {
        webView.evaluateJavaScript("window.scrollBy({top: -window.innerHeight * 0.8, behavior: 'smooth'})", completionHandler: nil)
    }
    func scrollDown() {
        webView.evaluateJavaScript("window.scrollBy({top: window.innerHeight * 0.8, behavior: 'smooth'})", completionHandler: nil)
    }

    /// Refresh the cache used by applicationDockMenu, which must build synchronously.
    private func refreshVisibleDockItems() {
        linksRefreshGeneration += 1
        let generation = linksRefreshGeneration
        visibleLinks { [weak self] links in
            guard let self = self, self.linksRefreshGeneration == generation else { return }
            self.cachedVisibleLinks = links
        }
        visibleButtons { [weak self] buttons in
            guard let self = self, self.linksRefreshGeneration == generation else { return }
            self.cachedVisibleButtons = buttons
        }
        visibleTextFields { [weak self] fields in
            guard let self = self, self.linksRefreshGeneration == generation else { return }
            self.cachedVisibleTextFields = fields
        }
    }

    /// Fetch all unique anchors intersecting the current viewport.
    private func visibleLinks(completion: @escaping ([(title: String, href: String)]) -> Void) {
        let pageURL = webView.url
        let js = """
        (function() {
            const out = [];
            const seen = new Set();
            const vh = window.innerHeight, vw = window.innerWidth;
            document.querySelectorAll('a[href]').forEach(a => {
                const r = a.getBoundingClientRect();
                const visible = r.bottom > 0 && r.top < vh && r.right > 0 && r.left < vw
                    && r.width > 0 && r.height > 0;
                if (!visible) return;
                const href = a.href;
                if (!href || seen.has(href)) return;
                seen.add(href);
                let text = (a.innerText || a.getAttribute('aria-label') || a.title || href).trim();
                text = text.replace(/\\s+/g, ' ');
                out.push({title: text || href, href: href});
            });
            return out;
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self, self.webView.url == pageURL else { return }
            let arr = (result as? [[String: String]]) ?? []
            let mapped = arr.compactMap { dict -> (String, String)? in
                guard let t = dict["title"], let h = dict["href"] else { return nil }
                return (t, h)
            }
            completion(mapped.map { (title: $0.0, href: $0.1) })
        }
    }

    /// Cache visible, button-like controls and tag each DOM element for later activation.
    private func visibleButtons(completion: @escaping ([(title: String, index: Int)]) -> Void) {
        let pageURL = webView.url
        let js = """
        (function() {
            const out = [];
            const seen = new Set();
            if (!window.__dockBrowserButtonIds) {
                window.__dockBrowserButtonIds = new WeakMap();
                window.__dockBrowserButtonNextId = 0;
            }
            const selector = 'button, input[type="submit"], input[type="button"], [role="button"], a[href]';
            const visibleInViewport = (el, r) => r.bottom > 0 && r.top < window.innerHeight
                && r.right > 0 && r.left < window.innerWidth && r.width > 0 && r.height > 0
                && getComputedStyle(el).visibility !== 'hidden'
                && getComputedStyle(el).display !== 'none'
                && Number(getComputedStyle(el).opacity) > 0;
            document.querySelectorAll(selector).forEach(el => {
                if (seen.has(el)) return;
                const r = el.getBoundingClientRect();
                if (!visibleInViewport(el, r)) return;
                if (el.matches('a[href]') && !el.matches('[role="button"]')) {
                    const style = getComputedStyle(el);
                    const classes = typeof el.className === 'string' ? el.className.split(/\\s+/) : [];
                    const isButtonStyled = classes.some(name => /^(btn|button)(-|$)/i.test(name))
                        || style.cursor === 'pointer'
                        && (style.backgroundColor !== 'rgba(0, 0, 0, 0)'
                            || (parseFloat(style.borderTopWidth) > 0 && style.borderTopStyle !== 'none')
                            || parseFloat(style.paddingLeft) + parseFloat(style.paddingRight) >= 16);
                    if (!isButtonStyled) return;
                }
                seen.add(el);
                let index = window.__dockBrowserButtonIds.get(el);
                if (index === undefined) {
                    index = window.__dockBrowserButtonNextId++;
                    window.__dockBrowserButtonIds.set(el, index);
                }
                el.setAttribute('data-dock-browser-button-index', String(index));
                const label = [el.innerText, el.getAttribute('aria-label'), el.value, el.title]
                    .map(value => (value || '').trim().replace(/\\s+/g, ' '))
                    .find(value => value.length > 0);
                const title = (label || 'Button').slice(0, 80);
                out.push({title: title, index: index});
            });
            return out;
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self, self.webView.url == pageURL else { return }
            let array = result as? [[String: Any]] ?? []
            let buttons = array.compactMap { item -> (title: String, index: Int)? in
                guard let title = item["title"] as? String, let index = item["index"] as? Int else { return nil }
                return (title: title, index: index)
            }
            completion(buttons)
        }
    }

    /// Cache visible editable controls and tag them for later menu selection.
    private func visibleTextFields(completion: @escaping ([(title: String, index: Int)]) -> Void) {
        let pageURL = webView.url
        let js = """
        (function() {
            const out = [];
            if (!window.__dockBrowserTextFieldIds) {
                window.__dockBrowserTextFieldIds = new WeakMap();
                window.__dockBrowserTextFieldNextId = 0;
            }
            const supportedTypes = new Set(['text', 'search', 'email', 'url', 'tel', 'password', 'number']);
            const selector = 'input, textarea, [contenteditable]';
            const visibleInViewport = (el, r) => r.bottom > 0 && r.top < window.innerHeight
                && r.right > 0 && r.left < window.innerWidth && r.width > 0 && r.height > 0
                && getComputedStyle(el).visibility !== 'hidden'
                && getComputedStyle(el).display !== 'none'
                && Number(getComputedStyle(el).opacity) > 0;
            document.querySelectorAll(selector).forEach(el => {
                if (el.matches('input')) {
                    const type = (el.getAttribute('type') || '').toLowerCase();
                    if (type && !supportedTypes.has(type)) return;
                } else if (el.matches('textarea')) {
                    // All textareas are editable text fields.
                } else if (!el.isContentEditable) {
                    return;
                }
                const r = el.getBoundingClientRect();
                if (!visibleInViewport(el, r)) return;
                let index = window.__dockBrowserTextFieldIds.get(el);
                if (index === undefined) {
                    index = window.__dockBrowserTextFieldNextId++;
                    window.__dockBrowserTextFieldIds.set(el, index);
                }
                el.setAttribute('data-dock-browser-text-field-index', String(index));
                const associatedLabel = el.labels ? Array.from(el.labels).map(label => label.innerText || label.textContent || '').join(' ').trim() : '';
                const label = [associatedLabel, el.getAttribute('placeholder'), el.getAttribute('aria-label'), el.getAttribute('name')]
                    .map(value => (value || '').trim().replace(/\\s+/g, ' '))
                    .find(value => value.length > 0);
                out.push({title: (label || (el.isContentEditable ? 'Editable text' : 'Text field')).slice(0, 100), index: index});
            });
            return out;
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self, self.webView.url == pageURL else { return }
            let array = result as? [[String: Any]] ?? []
            let fields = array.compactMap { item -> (title: String, index: Int)? in
                guard let title = item["title"] as? String, let index = item["index"] as? Int else { return nil }
                return (title: title, index: index)
            }
            completion(fields)
        }
    }

    /// Set a selected editable element's text and notify page listeners.
    func setVisibleTextField(index: Int, value: String) {
        let escapedValue = Self.javaScriptStringLiteral(value)
        let js = """
        (function() {
            const element = document.querySelector('[data-dock-browser-text-field-index="\(index)"]');
            if (!element) return;
            element.focus();
            if (element.isContentEditable) {
                element.textContent = \(escapedValue);
            } else {
                element.value = \(escapedValue);
            }
            element.dispatchEvent(new Event('input', {bubbles: true}));
            element.dispatchEvent(new Event('change', {bubbles: true}));
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private static func javaScriptStringLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value], options: []),
              let array = String(data: data, encoding: .utf8),
              array.count >= 2 else { return "\"\"" }
        return String(array.dropFirst().dropLast())
    }

    /// Activate the tagged DOM element identified by the cached menu entry.
    func clickVisibleButton(index: Int) {
        let js = """
        (function() {
            const element = document.querySelector('[data-dock-browser-button-index="\(index)"]');
            if (element) element.click();
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func open(url: URL) {
        webView.load(URLRequest(url: url))
    }

    // MARK: - Snapshot pour le Dock

    func refreshSnapshot() {
        guard !snapshotInFlight else { return }
        snapshotInFlight = true
        let config = WKSnapshotConfiguration()
        let tileSize = NSApp.dockTile.size
        let width = max(1, tileSize.width)
        config.rect = CGRect(origin: .zero, size: webView.bounds.size)
        config.snapshotWidth = NSNumber(value: Double(width))
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.snapshotInFlight = false
                guard let image = image else { return }
                self.onSnapshotUpdated?(image, self.currentTitle)
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        linksRefreshGeneration += 1
        cachedVisibleLinks = []
        cachedVisibleButtons = []
        cachedVisibleTextFields = []
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onTitleUpdated?(currentTitle)
        refreshVisibleDockItems()
        // Refresh again after paint; pages can populate their controls after navigation completes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshSnapshot()
            self?.refreshVisibleDockItems()
        }
    }

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Les target=_blank s'ouvrent dans la même WebView
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    // MARK: - Helpers

    private static func asURL(_ s: String) -> URL? {
        if s.hasPrefix("http://") || s.hasPrefix("https://") {
            return URL(string: s)
        }
        // Domaine sans schéma : contient un point et pas d'espace
        if s.contains("."), !s.contains(" "), let url = URL(string: "https://\(s)"), url.host != nil {
            return url
        }
        return nil
    }
}
