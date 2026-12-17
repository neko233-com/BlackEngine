import Network
import UIKit
import WebKit

// Keep the Web player on an isolated loopback origin so its ES modules,
// fetch, WebAssembly and secure-context features use normal browser policy.
@MainActor
final class WebFallback: NSObject, WKNavigationDelegate {
    private weak var controller: UIViewController?
    private let web: WKWebView
    private let listener: NWListener
    private let token = UUID().uuidString
    private var home: URL?
    private var resources: [String: URL] = [:]
    private var clients: [ObjectIdentifier: NWConnection] = [:]
    private var stopped = false

    init(controller: UIViewController) throws {
        guard let root = Bundle.main.url(forResource: "WebFallback", withExtension: nil),
              !FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appendingPathComponent("updates.json").path) else {
            throw PlayerError.signature
        }
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        let tcp = NWParameters.tcp
        tcp.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: tcp)
        self.controller = controller
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        for file in files {
            let name = file.lastPathComponent
            guard Self.mime[file.pathExtension] != nil,
                  name.range(of: #"^[a-z0-9_-]+\.[a-z0-9]+$"#, options: .regularExpression) != nil else { continue }
            resources["/\(token)/\(name)"] = file
        }
        guard resources["/\(token)/index.html"] != nil else { throw PlayerError.geometry }
        web.navigationDelegate = self
        web.scrollView.isScrollEnabled = false
        controller.view = web
        listener.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                switch state {
                case .ready:
                    guard let port = self.listener.port,
                          let url = URL(string: "http://127.0.0.1:\(port.rawValue)/\(self.token)/index.html") else {
                        self.fail("Missing local port")
                        return
                    }
                    self.home = url
                    self.web.load(URLRequest(url: url))
                case .failed(let error): self.fail(error.localizedDescription)
                default: break
                }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            DispatchQueue.main.async {
                guard let self, !self.stopped, self.clients.count < 16 else { connection.cancel(); return }
                self.clients[ObjectIdentifier(connection)] = connection
                connection.start(queue: .main)
                self.read(connection, Data())
                DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak connection] in
                    if let connection { self?.close(connection) }
                }
            }
        }
        listener.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            if let self, self.home == nil { self.fail("Local listener timed out") }
        }
    }

    private static let mime = [
        "html":"text/html; charset=utf-8", "mjs":"text/javascript", "wasm":"application/wasm",
        "wgsl":"text/plain", "json":"application/json", "png":"image/png",
        "bemesh":"application/octet-stream", "betex":"application/octet-stream", "beaudio":"application/octet-stream"
    ]

    private func read(_ connection: NWConnection, _ partial: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192 - partial.count) {
            [weak self] data, _, complete, error in
            DispatchQueue.main.async {
                guard let self, !self.stopped else { connection.cancel(); return }
                guard let data, error == nil else { self.close(connection); return }
                let bytes = partial + data
                guard bytes.range(of: Data("\r\n\r\n".utf8)) != nil else {
                    if complete || bytes.count >= 8192 { self.close(connection) }
                    else { self.read(connection, bytes) }
                    return
                }
                let lines = String(decoding: bytes, as: UTF8.self).components(separatedBy: "\r\n")
                let request = lines[0].split(separator: " ")
                guard let port = self.home?.port,
                      lines.contains(where: { $0.lowercased() == "host: 127.0.0.1:\(port)" }),
                      request.count == 3, request[0] == "GET", request[2] == "HTTP/1.1",
                      let file = self.resources[String(request[1])], let type = Self.mime[file.pathExtension],
                      let body = try? Data(contentsOf: file, options: .mappedIfSafe)
                else { self.close(connection); return }
                let headers = [
                    "HTTP/1.1 200 OK", "Content-Type: \(type)", "Content-Length: \(body.count)",
                    "Connection: close", "Cache-Control: no-store", "Referrer-Policy: no-referrer",
                    "X-Content-Type-Options: nosniff", "Cross-Origin-Resource-Policy: same-origin",
                    "Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'", "", ""
                ].joined(separator: "\r\n")
                connection.send(content: Data(headers.utf8), completion: .idempotent)
                connection.send(content: body, contentContext: .finalMessage, isComplete: true,
                                completion: .contentProcessed { [weak self] _ in
                    DispatchQueue.main.async { self?.close(connection) }
                })
            }
        }
    }

    private func close(_ connection: NWConnection) {
        clients.removeValue(forKey: ObjectIdentifier(connection))
        connection.cancel()
    }

    func stop() {
        stopped = true
        web.navigationDelegate = nil
        web.stopLoading()
        listener.cancel()
        clients.values.forEach { $0.cancel() }
        clients.removeAll()
    }

    private func fail(_ reason: String) {
        guard !stopped else { return }
        stop()
        let label = UILabel()
        label.numberOfLines = 0
        label.text = "BlackEngine Web fallback failed: \(reason)"
        controller?.view = label
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = action.targetFrame?.isMainFrame == true && home != nil && action.request.url == home
        decisionHandler(allowed ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fail(error.localizedDescription)
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail(error.localizedDescription)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        fail("Web process stopped")
    }
}
