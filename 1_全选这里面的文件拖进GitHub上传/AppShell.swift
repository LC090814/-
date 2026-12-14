import UIKit
import WebKit
import AVFoundation

final class SaveBridge: NSObject, WKScriptMessageHandler {
    private let saveURL: URL

    init(saveURL: URL) {
        self.saveURL = saveURL
        super.init()
    }

    func loadInitialBase64() -> String {
        guard let data = try? Data(contentsOf: saveURL),
              (try? JSONSerialization.jsonObject(with: data) as? [String: String]) != nil else {
            return ""
        }
        return data.base64EncodedString()
    }

    static func makeBootstrapJS(base64Save: String) -> String {
        return """
        (function(){
          var b64 = "\(base64Save)";
          var mem = {};
          if (b64.length > 0) {
            try {
              var bin = atob(b64);
              var bytes = new Uint8Array(bin.length);
              for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
              var txt = new TextDecoder('utf-8').decode(bytes);
              var parsed = JSON.parse(txt);
              if (parsed && typeof parsed === 'object') mem = parsed;
            } catch (e) { mem = {}; }
          }
          try {
            var origLS = window.localStorage;
            if (origLS) {
              for (var j = 0; j < origLS.length; j++) {
                var k = origLS.key(j);
                if (k && k !== '__ipad_ls_probe__' && !Object.prototype.hasOwnProperty.call(mem, k)) {
                  var v = origLS.getItem(k);
                  if (v !== null) mem[k] = v;
                }
              }
            }
          } catch (e) {}

          function flushNative() {
            try {
              if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.nativeSave) {
                var clean = {};
                Object.keys(mem).forEach(function(k){
                  if (k !== '__ipad_ls_probe__') clean[k] = mem[k];
                });
                window.webkit.messageHandlers.nativeSave.postMessage(JSON.stringify(clean));
              }
            } catch (e) {}
          }

          var bridgeStorage = {
            get length() { return Object.keys(mem).length; },
            key: function(n) {
              var ks = Object.keys(mem);
              return (n >= 0 && n < ks.length) ? ks[n] : null;
            },
            getItem: function(k) {
              var s = String(k);
              return Object.prototype.hasOwnProperty.call(mem, s) ? mem[s] : null;
            },
            setItem: function(k, v) {
              var s = String(k), val = String(v);
              mem[s] = val;
              if (s !== '__ipad_ls_probe__') flushNative();
            },
            removeItem: function(k) {
              var s = String(k);
              delete mem[s];
              if (s !== '__ipad_ls_probe__') flushNative();
            },
            clear: function() {
              mem = {};
              flushNative();
            }
          };

          try {
            Object.defineProperty(window, 'localStorage', {
              configurable: true,
              enumerable: true,
              get: function() { return bridgeStorage; }
            });
          } catch (e) {}
        })();
        """
    }

    func installScript(into ucc: WKUserContentController) {
        ucc.removeAllUserScripts()
        let js = SaveBridge.makeBootstrapJS(base64Save: loadInitialBase64())
        let script = WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        ucc.addUserScript(script)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "nativeSave",
              let body = message.body as? String,
              let data = body.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data) as? [String: String]) != nil else {
            return
        }
        try? data.write(to: saveURL, options: .atomic)
        installScript(into: userContentController)
    }
}

final class FullscreenWebView: WKWebView {
    override var safeAreaInsets: UIEdgeInsets { .zero }
}

final class GameViewController: UIViewController, WKNavigationDelegate {
    private var webView: FullscreenWebView!
    private var saveBridge: SaveBridge!

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.top, .bottom] }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        let darkBg = UIColor(red: 5.0 / 255.0, green: 8.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0)
        view.backgroundColor = darkBg

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let saveURL = docs.appendingPathComponent("lantern_save.json")
        saveBridge = SaveBridge(saveURL: saveURL)

        let ucc = WKUserContentController()
        ucc.add(saveBridge, name: "nativeSave")
        saveBridge.installScript(into: ucc)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController = ucc
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        webView = FullscreenWebView(frame: view.bounds, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = darkBg
        webView.scrollView.backgroundColor = darkBg
        webView.scrollView.bounces = false
        webView.scrollView.alwaysBounceVertical = false
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = false

        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        loadGame()
    }

    private func loadGame() {
        let htmlURL = Bundle.main.url(forResource: "index", withExtension: "html")
            ?? Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www")
        if let url = htmlURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        saveBridge.installScript(into: webView.configuration.userContentController)
        loadGame()
    }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        let win = UIWindow(frame: UIScreen.main.bounds)
        win.backgroundColor = UIColor(red: 5.0 / 255.0, green: 8.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0)
        win.rootViewController = GameViewController()
        win.makeKeyAndVisible()
        self.window = win
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return .landscape
    }
}
