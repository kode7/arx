import SwiftUI
import WebKit

struct WebPreviewView: NSViewRepresentable {
    let port: Int

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        // Enable file uploads
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        // Add message handler for blob downloads
        let contentController = config.userContentController
        contentController.add(context.coordinator, name: "downloadBlob")

        // Inject script to intercept blob downloads
        let downloadScript = WKUserScript(source: """
            (function() {
                // Store original createElement
                const originalCreateElement = document.createElement.bind(document);

                // Override createElement to intercept anchor downloads
                document.createElement = function(tagName) {
                    const element = originalCreateElement(tagName);

                    if (tagName.toLowerCase() === 'a') {
                        // Override click to intercept blob downloads
                        const originalClick = element.click.bind(element);
                        element.click = function() {
                            if (element.href && element.href.startsWith('blob:') && element.download) {
                                // Intercept blob download
                                fetch(element.href)
                                    .then(response => response.blob())
                                    .then(blob => {
                                        const reader = new FileReader();
                                        reader.onload = function() {
                                            const base64 = reader.result.split(',')[1];
                                            window.webkit.messageHandlers.downloadBlob.postMessage({
                                                filename: element.download,
                                                data: base64,
                                                mimeType: blob.type || 'application/octet-stream'
                                            });
                                        };
                                        reader.readAsDataURL(blob);
                                    })
                                    .catch(err => {
                                        console.error('Download intercept failed:', err);
                                        originalClick();
                                    });
                                return;
                            }
                            originalClick();
                        };
                    }

                    return element;
                };
            })();
            """, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        contentController.addUserScript(downloadScript)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let url = URL(string: "http://localhost:\(port)")!

        // Only reload if URL changed
        if webView.url != url {
            webView.load(URLRequest(url: url))
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        // Handle blob download messages from JavaScript
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "downloadBlob",
                  let body = message.body as? [String: Any],
                  let filename = body["filename"] as? String,
                  let base64Data = body["data"] as? String,
                  let data = Data(base64Encoded: base64Data) else {
                return
            }

            let savePanel = NSSavePanel()
            savePanel.nameFieldStringValue = filename
            savePanel.canCreateDirectories = true

            savePanel.begin { result in
                if result == .OK, let url = savePanel.url {
                    do {
                        try data.write(to: url)
                        debugPrint("File saved to: \(url.path)")
                    } catch {
                        debugPrint("Failed to save file: \(error.localizedDescription)")
                    }
                }
            }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            debugPrint("WebView navigation failed: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            debugPrint("WebView provisional navigation failed: \(error.localizedDescription)")
        }

        // Handle file downloads
        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        // Handle download policy
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
            // Check if this is a download link (blob: URL or has download attribute)
            if let url = navigationAction.request.url {
                if url.scheme == "blob" {
                    decisionHandler(.download, preferences)
                    return
                }
            }
            decisionHandler(.allow, preferences)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if let response = navigationResponse.response as? HTTPURLResponse {
                // Check for attachment content-disposition
                if let contentDisposition = response.value(forHTTPHeaderField: "Content-Disposition"),
                   contentDisposition.contains("attachment") {
                    decisionHandler(.download)
                    return
                }
            }
            decisionHandler(.allow)
        }

        // Handle file input (upload)
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.canChooseDirectories = parameters.allowsDirectories
            panel.canChooseFiles = true

            panel.begin { result in
                if result == .OK {
                    completionHandler(panel.urls)
                } else {
                    completionHandler(nil)
                }
            }
        }

        // Handle JavaScript alerts
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = NSAlert()
            alert.messageText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
            completionHandler()
        }

        // Handle JavaScript confirms
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = NSAlert()
            alert.messageText = message
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Cancel")
            let response = alert.runModal()
            completionHandler(response == .alertFirstButtonReturn)
        }
    }
}

extension WebPreviewView.Coordinator: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let savePanel = NSSavePanel()
        savePanel.nameFieldStringValue = suggestedFilename
        savePanel.canCreateDirectories = true

        savePanel.begin { result in
            if result == .OK {
                completionHandler(savePanel.url)
            } else {
                completionHandler(nil)
            }
        }
    }

    func downloadDidFinish(_ download: WKDownload) {
        debugPrint("Download finished")
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        debugPrint("Download failed: \(error.localizedDescription)")
    }
}

#Preview {
    WebPreviewView(port: 3000)
}
