#!/usr/bin/env swift

import Cocoa
import WebKit

// Import our modular components
// Note: In a real Swift project, these would be proper module imports
// For this single-file executable approach, we'll include them inline

// MARK: - Main App Delegate

@objc class AppDelegate: NSObject, NSApplicationDelegate, MCPServiceManagerDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    private var settingsWindowController: SettingsWindowController?
    private var mcpServiceManager: MCPServiceManager?
    
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        // App als GUI-App konfigurieren
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        
        setupMenu()
        setupWindow()
        setupWebView()
        setupMCPServices()
        loadHTMLContent()
    }
    
    func applicationWillTerminate(_ aNotification: Notification) {
        // Ensure MCP clients are properly cleaned up before app termination
        mcpServiceManager?.disconnectAll()
        print("🛑 Application terminating - MCP clients disconnected")
    }
    
    func setupWindow() {
        let windowRect = NSRect(x: 100, y: 100, width: 1000, height: 700)
        window = NSWindow(
            contentRect: windowRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        
        window.title = "🦙 Ollama Chat"
        window.center()
        window.makeKeyAndOrderFront(nil)
        
        // Custom App Icon erstellen
        NSApp.createCustomAppIcon()
    }
    
    func setupWebView() {
        let webConfiguration = WebViewSetupUtilities.setupWebViewConfiguration()
        
        // Add MCP message handlers
        WebViewSetupUtilities.addMCPMessageHandlers(to: webConfiguration.userContentController, handler: self)
        
        // WebView erstellen und konfigurieren
        webView = WKWebView(frame: .zero, configuration: webConfiguration)
        WebViewSetupUtilities.configureWebView(webView, delegate: self)
        
        // WebView zum Window hinzufügen
        window.contentView = webView
    }
    
    func setupMCPServices() {
        mcpServiceManager = MCPServiceManager()
        mcpServiceManager?.delegate = self
        
        // Initialize MCP clients asynchronously
        Task {
            await mcpServiceManager?.initializeMCPClients()
        }
    }
    
    func setupMenu() {
        NSApp.mainMenu = MenuSetupUtilities.setupMainMenu()
    }
    
    func loadHTMLContent() {
        let htmlContent = HTMLContentGenerator.generateChatHTML()
        
        // Base URL für lokale Ressourcen setzen
        let baseURL = URL(string: "file:///")!
        webView.loadHTMLString(htmlContent, baseURL: baseURL)
        
        // Debug-Info
        print("🔧 Loading HTML content...")
    }
    
    // MARK: - Menu Actions
    
    @objc func showAbout() {
        let alert = NSAlert()
        alert.messageText = "OllamaChat"
        alert.informativeText = "A native macOS chat application for Ollama models.\n\nBuilt with WebKit and Swift."
        alert.addButton(withTitle: "OK")
        alert.icon = NSApp.applicationIconImage
        alert.runModal()
    }
    
    @objc func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController()
            settingsWindowController?.loadWindow() // Explicitly load the window
        }
        
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.center()
    }
    
    @objc func newChat() {
        webView.evaluateJavaScript("clearChat();") { _, error in
            if let error = error {
                print("Error clearing chat: \(error)")
            }
        }
    }
    
    @objc func saveChat() {
        webView.evaluateJavaScript("JSON.stringify(chatHistory);") { result, error in
            if let error = error {
                print("Error getting chat history: \(error)")
                return
            }
            
            guard let jsonString = result as? String else {
                print("Failed to get chat history as string")
                return
            }
            
            let savePanel = NSSavePanel()
            savePanel.title = "Save Chat"
            savePanel.nameFieldStringValue = "chat_\(Date().timeIntervalSince1970).json"
            savePanel.allowedContentTypes = [.json]
            
            if savePanel.runModal() == .OK {
                if let url = savePanel.url {
                    do {
                        try jsonString.write(to: url, atomically: true, encoding: .utf8)
                        print("Chat saved successfully")
                    } catch {
                        print("Error saving chat: \(error)")
                    }
                }
            }
        }
    }
    
    @objc func exportChat() {
        webView.evaluateJavaScript("document.getElementById('chat-container').innerHTML;") { result, error in
            if let error = error {
                print("Error getting chat HTML: \(error)")
                return
            }
            
            guard let htmlContent = result as? String else {
                print("Failed to get chat HTML")
                return
            }
            
            let fullHTML = """
            <!DOCTYPE html>
            <html>
            <head>
                <meta charset="UTF-8">
                <title>OllamaChat Export</title>
                <style>
                    body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; padding: 20px; }
                    .message { margin: 10px 0; padding: 10px; border-radius: 8px; }
                    .user-message { background: #007AFF; color: white; margin-left: 40px; }
                    .bot-message { background: #F2F2F7; margin-right: 40px; }
                    .system-message { background: #FFF3CD; color: #856404; text-align: center; }
                </style>
            </head>
            <body>
                <h1>OllamaChat Export</h1>
                <div>\(htmlContent)</div>
            </body>
            </html>
            """
            
            let savePanel = NSSavePanel()
            savePanel.title = "Export Chat"
            savePanel.nameFieldStringValue = "chat_export_\(Date().timeIntervalSince1970).html"
            savePanel.allowedContentTypes = [.html]
            
            if savePanel.runModal() == .OK {
                if let url = savePanel.url {
                    do {
                        try fullHTML.write(to: url, atomically: true, encoding: .utf8)
                        print("Chat exported successfully")
                    } catch {
                        print("Error exporting chat: \(error)")
                    }
                }
            }
        }
    }
    
    @objc func copyText() {
        webView.evaluateJavaScript("window.getSelection().toString();") { result, error in
            if let error = error {
                print("Error getting selection: \(error)")
                return
            }
            
            if let selectedText = result as? String, !selectedText.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(selectedText, forType: .string)
                print("Text copied to clipboard")
            } else {
                print("No text selected")
            }
        }
    }
    
    @objc func pasteText() {
        if let clipboardString = NSPasteboard.general.string(forType: .string) {
            // Properly escape the string for JavaScript
            let escapedString = clipboardString
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\r", with: "\\r")
                .replacingOccurrences(of: "\t", with: "\\t")
            
            // Store current value before pasting for undo functionality
            webView.evaluateJavaScript("window.lastInputValue = document.getElementById('user-input').value;") { _, _ in }
            
            webView.evaluateJavaScript("document.getElementById('user-input').value += '\(escapedString)';") { _, error in
                if let error = error {
                    print("Error pasting text: \(error)")
                }
            }
        }
    }
    
    @objc func undoInput() {
        webView.evaluateJavaScript("""
            const inputField = document.getElementById('user-input');
            if (window.lastInputValue !== undefined) {
                inputField.value = window.lastInputValue;
                console.log('Undo applied');
            } else {
                console.log('No previous state to undo');
            }
        """) { _, error in
            if let error = error {
                print("Error undoing input: \(error)")
            }
        }
    }
    
    @objc func selectAll() {
        webView.evaluateJavaScript("document.execCommand('selectAll');") { _, error in
            if let error = error {
                print("Error selecting all: \(error)")
            }
        }
    }
    
    @objc func clearChat() {
        webView.evaluateJavaScript("clearChat();") { _, error in
            if let error = error {
                print("Error clearing chat: \(error)")
            }
        }
    }
    
    @objc func zoomIn() {
        webView.evaluateJavaScript("document.body.style.zoom = (parseFloat(document.body.style.zoom) || 1) + 0.1;") { _, error in
            if let error = error {
                print("Error zooming in: \(error)")
            }
        }
    }
    
    @objc func zoomOut() {
        webView.evaluateJavaScript("document.body.style.zoom = Math.max(0.5, (parseFloat(document.body.style.zoom) || 1) - 0.1);") { _, error in
            if let error = error {
                print("Error zooming out: \(error)")
            }
        }
    }
    
    @objc func resetZoom() {
        webView.evaluateJavaScript("document.body.style.zoom = 1;") { _, error in
            if let error = error {
                print("Error resetting zoom: \(error)")
            }
        }
    }
    
    @objc func toggleDeveloperTools() {
        if #available(macOS 11.0, *) {
            webView.configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        }
        
        webView.evaluateJavaScript("console.log('Developer tools toggled');") { _, error in
            if let error = error {
                print("Error toggling developer tools: \(error)")
            }
        }
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
    
    // MARK: - MCPServiceManagerDelegate
    
    func mcpServiceManager(_ manager: MCPServiceManager, didConnectServer serverName: String) {
        print("✅ MCP Server connected: \(serverName)")
        Task {
            await handleGetMCPServers() // Update UI
            print("🔧 Automatically calling handleGetMCPTools() after server connection")
            await handleGetMCPTools() // Also update tools when server connects
        }
    }
    
    func mcpServiceManager(_ manager: MCPServiceManager, didDisconnectServer serverName: String, error: Error?) {
        if let error = error {
            print("❌ MCP Server disconnected: \(serverName) - \(error)")
        } else {
            print("🔌 MCP Server disconnected: \(serverName)")
        }
        Task {
            await handleGetMCPServers() // Update UI
        }
    }
}

// MARK: - App Entry Point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()