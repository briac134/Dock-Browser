import Cocoa
import WebKit

/// Le navigateur lui-même : une WKWebView hors écran, sans fenêtre.
/// Elle vit dans une fenêtre invisible pour que WebKit fonctionne correctement
/// (rendu, snapshot, JavaScript).
final class BrowserController: NSObject, WKNavigationDelegate {

    private let webView: WKWebView
    private let hiddenWindow: NSWindow

    var onSnapshotUpdated: ((NSImage, String) -> Void)?
    var onTitleUpdated: ((String) -> Void)?

    private var snapshotTimer: Timer?
    private var linksRefreshTimer: Timer?
    private var linksRefreshGeneration = 0
    private(set) var cachedVisibleLinks: [(title: String, href: String)] = []

    var currentTitle: String { webView.title ?? "Sans titre" }
    var currentURL: URL? { webView.url }

    override init() {
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.allowsAirPlayForMediaPlayback = true

        // Taille du viewport "virtuel" utilisé pour le rendu et le snapshot
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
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

        // Mise à jour du snapshot périodique
        snapshotTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.refreshSnapshot()
        }
        // Keep Dock-menu contents fresh after scrolling or dynamic page updates.
        linksRefreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshVisibleLinks()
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
            let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            if let search = URL(string: "https://www.google.com/search?q=\(query)") {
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
    func refreshVisibleLinks() {
        linksRefreshGeneration += 1
        let generation = linksRefreshGeneration
        visibleLinks { [weak self] links in
            guard let self = self, self.linksRefreshGeneration == generation else { return }
            self.cachedVisibleLinks = links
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

    func open(url: URL) {
        webView.load(URLRequest(url: url))
    }

    // MARK: - Snapshot pour le Dock

    func refreshSnapshot() {
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = NSNumber(value: 512)
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            guard let self = self, let image = image else { return }
            self.onSnapshotUpdated?(image, self.currentTitle)
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        linksRefreshGeneration += 1
        cachedVisibleLinks = []
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onTitleUpdated?(currentTitle)
        refreshVisibleLinks()
        // Refresh again after paint; pages can populate links after navigation completes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshSnapshot()
            self?.refreshVisibleLinks()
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
