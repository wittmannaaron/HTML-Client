#!/usr/bin/env swift

import Cocoa
import WebKit

// MARK: - WebKit Delegate Extensions

extension AppDelegate: WKNavigationDelegate {
    
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        
        // Allow navigation for initial page load and same-origin requests
        if navigationAction.navigationType == .other || url.scheme == "data" || url.scheme == "about" {
            print("🔗 Allowing internal navigation to: \(url.absoluteString)")
            decisionHandler(.allow)
            return
        }
        
        // Intercept link clicks and open in default application
        if navigationAction.navigationType == .linkActivated {
            print("🔗 Opening external link in default application: \(url.absoluteString)")
            
            // Open URL in default application (browser for web links, appropriate app for files)
            NSWorkspace.shared.open(url)
            
            // Cancel navigation in WebKit
            decisionHandler(.cancel)
            return
        }
        
        // Allow other types of navigation
        print("🔗 Navigation to: \(url.absoluteString)")
        decisionHandler(.allow)
    }
    
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        print("📄 Response: \(navigationResponse.response.url?.absoluteString ?? "unknown")")
        decisionHandler(.allow)
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        print("✅ Page loaded successfully")
    }
    
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("❌ Navigation failed: \(error.localizedDescription)")
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("❌ Provisional navigation failed: \(error.localizedDescription)")
    }
}

// MARK: - WebKit UI Delegate Extensions

extension AppDelegate: WKUIDelegate {
    
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = "JavaScript Alert"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        completionHandler()
    }
    
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = "JavaScript Confirm"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        completionHandler(response == .alertFirstButtonReturn)
    }
}

// MARK: - WebKit Script Message Handler Extensions

extension AppDelegate: WKScriptMessageHandler {
    
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        Task {
            switch message.name {
            case "getMCPServers":
                await handleGetMCPServers()
            case "sendMCPMessage":
                if let messageBody = message.body as? [String: Any] {
                    await handleSendMCPMessage(messageBody)
                }
            case "getMCPTools":
                await handleGetMCPTools()
            case "callMCPTool":
                if let messageBody = message.body as? [String: Any] {
                    await handleCallMCPTool(messageBody)
                }
            default:
                print("Unknown message: \(message.name)")
            }
        }
    }
    
    @MainActor
    private func handleGetMCPServers() async {
        let servers = mcpServiceManager?.getAvailableServers() ?? []
        let serverData = servers.map { server in
            [
                "name": server.name,
                "enabled": server.enabled,
                "connected": mcpServiceManager?.isServerConnected(server.name) ?? false
            ]
        }
        
        let jsonData = try? JSONSerialization.data(withJSONObject: serverData)
        let jsonString = String(data: jsonData ?? Data(), encoding: .utf8) ?? "[]"
        
        webView.evaluateJavaScript("window.updateMCPServers(\(jsonString));") { _, error in
            if let error = error {
                print("Error updating MCP servers: \(error)")
            }
        }
    }
    
    private func handleSendMCPMessage(_ messageBody: [String: Any]) async {
        guard let prompt = messageBody["prompt"] as? String,
              let model = messageBody["model"] as? String,
              let requestId = messageBody["requestId"] as? String else {
            print("Invalid MCP message format")
            return
        }
        
        do {
            // Send message through MCP service manager
            print("🔧 Attempting to send message via MCP: \(prompt.prefix(50))...")
            
            if mcpServiceManager == nil {
                print("❌ MCP Service Manager is nil!")
            } else {
                print("✅ MCP Service Manager exists")
            }
            
            let response = await mcpServiceManager?.sendMessage(prompt: prompt, model: model)
            
            if let actualResponse = response {
                print("📤 MCP response received: \(actualResponse.prefix(100))...")
                
                let escapedResponse = actualResponse
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "'", with: "\\'")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                    .replacingOccurrences(of: "\r", with: "\\r")
                
                let escapedRequestId = requestId
                    .replacingOccurrences(of: "'", with: "\\'")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                
                await MainActor.run {
                    webView.evaluateJavaScript("window.handleMCPResponse('\(escapedRequestId)', '\(escapedResponse)');") { _, error in
                        if let error = error {
                            print("Error handling MCP response: \(error)")
                        }
                    }
                }
            } else {
                print("📤 MCP returned nil - JavaScript will fall back to direct Ollama")
                // Don't call handleMCPResponse - let JavaScript timeout and use fallback
            }
        } catch {
            print("Error in MCP message handling: \(error)")
            // Send error response back to JavaScript
            await MainActor.run {
                webView.evaluateJavaScript("window.handleMCPResponse('\(requestId)', 'Error: \(error.localizedDescription)');") { _, _ in }
            }
        }
    }
    
    @MainActor
    private func handleGetMCPTools() async {
        print("🔧 handleGetMCPTools() called")
        let tools = await mcpServiceManager?.getAvailableTools() ?? []
        print("🔧 Retrieved \(tools.count) tools from MCP service manager")
        
        let toolData = tools.map { tool in
            print("🛠️ Processing tool: \(tool.name) from \(tool.server ?? "unknown")")
            return [
                "name": tool.name,
                "description": tool.description ?? "",
                "server": tool.server ?? ""
            ]
        }
        
        let jsonData = try? JSONSerialization.data(withJSONObject: toolData)
        let jsonString = String(data: jsonData ?? Data(), encoding: .utf8) ?? "[]"
        
        print("🔧 Sending \(tools.count) tools to JavaScript: \(jsonString.prefix(200))...")
        
        webView.evaluateJavaScript("window.updateMCPTools(\(jsonString));") { _, error in
            if let error = error {
                print("❌ Error updating MCP tools: \(error)")
            } else {
                print("✅ Successfully sent MCP tools to JavaScript")
            }
        }
    }
    
    private func handleCallMCPTool(_ messageBody: [String: Any]) async {
        guard let toolName = messageBody["toolName"] as? String,
              let requestId = messageBody["requestId"] as? String,
              let arguments = messageBody["arguments"] as? [String: Any] else {
            print("❌ Invalid MCP tool call format")
            return
        }
        
        print("🛠️ Calling MCP tool: \(toolName) with arguments: \(arguments)")
        
        do {
            // Call the tool through MCP service manager
            let result = await mcpServiceManager?.callTool(name: toolName, arguments: arguments)
            
            if let toolResult = result {
                print("✅ MCP tool call successful: \(String(describing: toolResult).prefix(200))...")
                
                // Format the result for display
                let formattedResult = formatToolResult(toolResult)
                
                let escapedResult = formattedResult
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "'", with: "\\'")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                    .replacingOccurrences(of: "\r", with: "\\r")
                
                let escapedRequestId = requestId
                    .replacingOccurrences(of: "'", with: "\\'")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                
                await MainActor.run {
                    webView.evaluateJavaScript("window.handleMCPToolResponse('\(escapedRequestId)', '\(escapedResult)', null);") { _, error in
                        if let error = error {
                            print("Error handling MCP tool response: \(error)")
                        }
                    }
                }
            } else {
                print("❌ MCP tool call returned nil")
                await MainActor.run {
                    webView.evaluateJavaScript("window.handleMCPToolResponse('\(requestId)', null, 'Tool call returned no result');") { _, _ in }
                }
            }
        } catch {
            print("❌ Error calling MCP tool: \(error)")
            let errorMessage = error.localizedDescription
                .replacingOccurrences(of: "'", with: "\\'")
                .replacingOccurrences(of: "\"", with: "\\\"")
            
            await MainActor.run {
                webView.evaluateJavaScript("window.handleMCPToolResponse('\(requestId)', null, '\(errorMessage)');") { _, _ in }
            }
        }
    }
    
    private func formatToolResult(_ result: MCPResult) -> String {
        // Format the MCP result for display
        if let content = result.content, !content.isEmpty {
            var formattedContent = ""
            for item in content {
                if let text = item.text {
                    formattedContent += text + "\n"
                } else if let data = item.data {
                    formattedContent += "Data: \(data)\n"
                }
            }
            return formattedContent.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        // Fallback: try to serialize the entire result as JSON
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(result)
            if let jsonString = String(data: data, encoding: .utf8) {
                return jsonString
            }
        } catch {
            print("Error formatting tool result: \(error)")
        }
        
        return "Tool executed successfully (no formatted output available)"
    }
}

// MARK: - WebView Setup Utilities

class WebViewSetupUtilities {
    
    static func setupWebViewConfiguration() -> WKWebViewConfiguration {
        let webConfiguration = WKWebViewConfiguration()
        
        // Grundlegende Berechtigungen setzen
        webConfiguration.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        webConfiguration.setValue(true, forKey: "allowUniversalAccessFromFileURLs")
        webConfiguration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        webConfiguration.preferences.setValue(true, forKey: "javaScriptCanAccessClipboard")
        webConfiguration.preferences.setValue(true, forKey: "DOMPasteAllowed")
        // JavaScript ist standardmäßig aktiviert, keine explizite Einstellung nötig
        
        // User Content Controller für CORS
        let userContentController = WKUserContentController()
        
        let corsScript = JavaScriptBridgeUtilities.createCORSScript()
        let corsUserScript = WKUserScript(source: corsScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        userContentController.addUserScript(corsUserScript)
        
        webConfiguration.userContentController = userContentController
        
        // Sicherheitsbeschränkungen lockern
        if #available(macOS 10.15, *) {
            webConfiguration.limitsNavigationsToAppBoundDomains = false
        }
        if #available(macOS 11.0, *) {
            webConfiguration.defaultWebpagePreferences.allowsContentJavaScript = true
        }
        
        return webConfiguration
    }
    
    static func addMCPMessageHandlers(to userContentController: WKUserContentController, handler: WKScriptMessageHandler) {
        // Add MCP message handlers
        userContentController.add(handler, name: "getMCPServers")
        userContentController.add(handler, name: "sendMCPMessage")
        userContentController.add(handler, name: "getMCPTools")
        userContentController.add(handler, name: "callMCPTool")
    }
    
    static func configureWebView(_ webView: WKWebView, delegate: NSObject & WKNavigationDelegate & WKUIDelegate) {
        webView.navigationDelegate = delegate
        webView.uiDelegate = delegate
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
    }
}