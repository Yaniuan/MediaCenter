import SwiftUI
import WebKit
import Combine

// MARK: - Multi-tab model

struct PlatformTab: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var title: String = ""
    init(url: URL) { self.url = url }
    static func == (lhs: PlatformTab, rhs: PlatformTab) -> Bool { lhs.id == rhs.id }
}

// MARK: - Shared Manager

@MainActor
@Observable
final class PersistentWebViewManager {
    static let persistentPlatforms: Set<MediaPlatform> = [.douyin, .github, .zhihu, .bilibili, .google, .bing]
    static let multiTabPlatforms: Set<MediaPlatform> = [.github, .google, .bing]
    static let defaultURLs: [MediaPlatform: URL] = [
        .douyin: URL(string: "https://www.douyin.com")!,
        .github: URL(string: "https://github.com")!,
        .zhihu: URL(string: "https://www.zhihu.com")!,
        .bilibili: URL(string: "https://www.bilibili.com")!,
        .google: URL(string: "https://www.google.com")!,
        .bing: URL(string: "https://www.bing.com")!,
    ]

    /// Platform → array of tabs (for multi-tab platforms)
    private(set) var tabGroups: [MediaPlatform: [PlatformTab]] = [:]
    /// Platform → currently active tab id
    private(set) var activeTabs: [MediaPlatform: UUID] = [:]
    private var tabCounters: [MediaPlatform: Int] = [:]

    /// Platform → WebView (single-tab) or [tabID: WebView] (multi-tab)
    private var webViews: [MediaPlatform: NSView] = [:]
    private var multiTabWebViews: [MediaPlatform: [UUID: WKWebView]] = [:]

    func webView(for platform: MediaPlatform) -> WKWebView? {
        return webViews[platform] as? WKWebView
    }

    func multiTabWebView(for platform: MediaPlatform, tabID: UUID) -> WKWebView? {
        return multiTabWebViews[platform]?[tabID]
    }

    func ensureTabs(for platform: MediaPlatform) {
        guard Self.multiTabPlatforms.contains(platform) else { return }
        if tabGroups[platform] == nil, let url = Self.defaultURLs[platform] {
            var tab = PlatformTab(url: url)
            let count = (tabCounters[platform] ?? 0) + 1
            tabCounters[platform] = count
            tab.title = "标签页\(count)"
            tabGroups[platform] = [tab]
            activeTabs[platform] = tab.id
        }
    }

    func addTab(for platform: MediaPlatform) {
        guard Self.multiTabPlatforms.contains(platform) else { return }
        let url = Self.defaultURLs[platform] ?? URL(string: "about:blank")!
        var tab = PlatformTab(url: url)
        let count = (tabCounters[platform] ?? 0) + 1
        tabCounters[platform] = count
        tab.title = "标签页\(count)"
        tabGroups[platform, default: []].append(tab)
        activeTabs[platform] = tab.id
    }

    func closeTab(_ tabID: UUID, platform: MediaPlatform) {
        guard var tabs = tabGroups[platform], tabs.count > 1 else { return }
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs.remove(at: idx)
        if activeTabs[platform] == tabID {
            activeTabs[platform] = tabs[max(0, idx - 1)].id
        }
        tabGroups[platform] = tabs
        multiTabWebViews[platform]?.removeValue(forKey: tabID)
    }

    func renameTab(_ tabID: UUID, platform: MediaPlatform, to newTitle: String) {
        guard var tabs = tabGroups[platform],
              let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[idx].title = newTitle
        tabGroups[platform] = tabs
    }

    func setActiveTab(_ tabID: UUID, platform: MediaPlatform) {
        activeTabs[platform] = tabID
    }

    func registerWebView(_ wv: WKWebView, for platform: MediaPlatform) {
        webViews[platform] = wv
    }

    func registerMultiTabWebView(_ wv: WKWebView, for platform: MediaPlatform, tabID: UUID) {
        multiTabWebViews[platform, default: [:]][tabID] = wv
    }
}

// MARK: - Single-tab Persistent WebView Wrapper

struct PersistentSingleWebView: NSViewRepresentable {
    let url: URL
    let platform: MediaPlatform
    let isVisible: Bool
    @Environment(PersistentWebViewManager.self) private var manager

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        // CSS injection to fix cursor / data-detector issues on macOS (MutationObserver for SPA)
        let cssJS = """
        (function(){
          var css="*{cursor:auto!important}input,textarea,[contenteditable]{cursor:text!important}a,a *,button,[role=button],summary,select,label[for],input[type=submit],input[type=button],input[type=reset],input[type=file],details,.btn,[onclick]{cursor:pointer!important}";
          var style=document.createElement('style');
          style.id='mediacenter-cursor-fix';
          style.textContent=css;
          document.head.appendChild(style);
          new MutationObserver(function(){
            if(!document.getElementById('mediacenter-cursor-fix'))document.head.appendChild(style.cloneNode(true))
          }).observe(document.documentElement||document.body,{childList:true,subtree:true});
        })();
        """
        let script = WKUserScript(source: cssJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        view.load(URLRequest(url: url))
        manager.registerWebView(view, for: platform)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if !isVisible {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(function(e){e.pause()})")
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            // Allow standard web schemes + javascript/bookmarklets
            if ["http", "https", "about", "data", "blob", "file"].contains(scheme) {
                decisionHandler(.allow); return
            }
            // Open external schemes (mailto, tel, etc.) in system handler
            if scheme != "" && scheme != "javascript" {
                NSWorkspace.shared.open(navURL)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, createWebViewWith config: WKWebViewConfiguration,
                     for action: WKNavigationAction, features: WKWindowFeatures) -> WKWebView? {
            if let u = action.request.url { webView.load(URLRequest(url: u)) }; return nil
        }
        // Handle JavaScript alerts
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            completionHandler(defaultText)
        }
    }
}

// MARK: - Multi-tab Persistent WebView Wrapper

struct PersistentMultiTabWebView: NSViewRepresentable {
    let url: URL
    let platform: MediaPlatform
    let tabID: UUID
    let isVisible: Bool
    @Environment(PersistentWebViewManager.self) private var manager

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        // CSS injection to fix cursor / data-detector issues on macOS (MutationObserver for SPA)
        let cssJS = """
        (function(){
          var css="*{cursor:auto!important}input,textarea,[contenteditable]{cursor:text!important}a,a *,button,[role=button],summary,select,label[for],input[type=submit],input[type=button],input[type=reset],input[type=file],details,.btn,[onclick]{cursor:pointer!important}";
          var style=document.createElement('style');
          style.id='mediacenter-cursor-fix';
          style.textContent=css;
          document.head.appendChild(style);
          new MutationObserver(function(){
            if(!document.getElementById('mediacenter-cursor-fix'))document.head.appendChild(style.cloneNode(true))
          }).observe(document.documentElement||document.body,{childList:true,subtree:true});
        })();
        """
        let script = WKUserScript(source: cssJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        view.load(URLRequest(url: url))
        manager.registerMultiTabWebView(view, for: platform, tabID: tabID)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if !isVisible {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(function(e){e.pause()})")
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            // Allow standard web schemes + javascript/bookmarklets
            if ["http", "https", "about", "data", "blob", "file"].contains(scheme) {
                decisionHandler(.allow); return
            }
            // Open external schemes (mailto, tel, etc.) in system handler
            if scheme != "" && scheme != "javascript" {
                NSWorkspace.shared.open(navURL)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, createWebViewWith config: WKWebViewConfiguration,
                     for action: WKNavigationAction, features: WKWindowFeatures) -> WKWebView? {
            if let u = action.request.url { webView.load(URLRequest(url: u)) }; return nil
        }
        // Handle JavaScript alerts
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            completionHandler(defaultText)
        }
    }
}
