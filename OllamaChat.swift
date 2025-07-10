#!/usr/bin/env swift

import Cocoa
import WebKit

@objc class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, MCPServiceManagerDelegate {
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
        createCustomAppIcon()
    }
    
    func setupWebView() {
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
        
        let corsScript = """
        console.log('🔧 WebKit CORS override loaded');
        
        const originalFetch = window.fetch;
        window.fetch = function(url, options = {}) {
            console.log('📡 Fetch request to:', url);
            
            const newOptions = {
                ...options,
                mode: 'cors',
                credentials: 'omit',
                cache: 'no-cache',
                referrerPolicy: 'no-referrer'
            };
            
            if (newOptions.headers) {
                delete newOptions.headers['Origin'];
                delete newOptions.headers['Referer'];
            }
            
            return originalFetch(url, newOptions)
                .then(response => {
                    console.log('✅ Fetch success:', response.status);
                    return response;
                })
                .catch(error => {
                    console.log('❌ Fetch error:', error);
                    return originalFetch(url, {
                        ...newOptions,
                        mode: 'no-cors'
                    }).then(response => {
                        console.log('🔄 Fallback success:', response.status);
                        return response;
                    });
                });
        };
        """
        
        let corsUserScript = WKUserScript(source: corsScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        userContentController.addUserScript(corsUserScript)
        
        // Add MCP message handlers
        userContentController.add(self, name: "getMCPServers")
        userContentController.add(self, name: "sendMCPMessage")
        userContentController.add(self, name: "getMCPTools")
        
        webConfiguration.userContentController = userContentController
        
        // Sicherheitsbeschränkungen lockern
        if #available(macOS 10.15, *) {
            webConfiguration.limitsNavigationsToAppBoundDomains = false
        }
        if #available(macOS 11.0, *) {
            webConfiguration.defaultWebpagePreferences.allowsContentJavaScript = true
        }
        
        // WebView erstellen und konfigurieren
        webView = WKWebView(frame: .zero, configuration: webConfiguration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
        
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
        let mainMenu = NSMenu()
        
        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        
        let appName = Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "OllamaChat"
        
        appMenu.addItem(withTitle: "About \(appName)", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Settings...", action: #selector(showSettings), keyEquivalent: ",")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthersItem = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        
        // File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        
        fileMenu.addItem(withTitle: "New Chat", action: #selector(newChat), keyEquivalent: "n")
        fileMenu.addItem(NSMenuItem.separator())
        fileMenu.addItem(withTitle: "Save Chat", action: #selector(saveChat), keyEquivalent: "s")
        fileMenu.addItem(withTitle: "Export Chat", action: #selector(exportChat), keyEquivalent: "e")
        fileMenu.addItem(NSMenuItem.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)
        
        // Edit Menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        
        editMenu.addItem(withTitle: "Undo", action: #selector(undoInput), keyEquivalent: "z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Copy", action: #selector(copyText), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(pasteText), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(selectAll), keyEquivalent: "a")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Clear Chat", action: #selector(clearChat), keyEquivalent: "k")
        
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        
        // View Menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        
        viewMenu.addItem(withTitle: "Zoom In", action: #selector(zoomIn), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out", action: #selector(zoomOut), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Reset Zoom", action: #selector(resetZoom), keyEquivalent: "0")
        viewMenu.addItem(NSMenuItem.separator())
        viewMenu.addItem(withTitle: "Toggle Developer Tools", action: #selector(toggleDeveloperTools), keyEquivalent: "i")
        let devToolsItem = viewMenu.item(withTitle: "Toggle Developer Tools")
        devToolsItem?.keyEquivalentModifierMask = [.command, .option]
        
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)
        
        // Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.zoom(_:)), keyEquivalent: "")
        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        
        NSApp.mainMenu = mainMenu
    }
    
    func loadHTMLContent() {
        let htmlContent = """
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ollama Chat</title>
    
    <!-- Markdown and Syntax Highlighting Libraries -->
    <script src="https://cdn.jsdelivr.net/npm/marked@11.1.1/marked.min.js"></script>
    <script src="https://cdn.jsdelivr.net/npm/highlight.js@11.9.0/lib/highlight.min.js"></script>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/highlight.js@11.9.0/styles/github.min.css">
    
    <style>
        * {
            box-sizing: border-box;
        }
        
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            margin: 0;
            padding: 20px;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            min-height: 100vh;
            display: flex;
            flex-direction: column;
        }
        
        .container {
            background: rgba(255, 255, 255, 0.95);
            backdrop-filter: blur(10px);
            border-radius: 15px;
            padding: 25px;
            box-shadow: 0 8px 32px rgba(0,0,0,0.1);
            flex: 1;
            display: flex;
            flex-direction: column;
            min-height: 0;
        }
        
        .header {
            display: flex;
            align-items: center;
            justify-content: space-between;
            margin-bottom: 20px;
            padding-bottom: 15px;
            border-bottom: 2px solid #f0f0f0;
        }
        
        h1 {
            color: #333;
            margin: 0;
            font-size: 24px;
            font-weight: 600;
        }
        
        .status-indicator {
            width: 12px;
            height: 12px;
            border-radius: 50%;
            background-color: #ff4757;
            transition: background-color 0.3s;
        }
        
        .status-indicator.connected {
            background-color: #2ed573;
        }
        
        .controls {
            display: flex;
            gap: 10px;
            margin-bottom: 20px;
            flex-wrap: wrap;
        }
        
        select, input[type="text"], button {
            padding: 12px 16px;
            border: 1px solid #ddd;
            border-radius: 8px;
            font-size: 14px;
            font-family: inherit;
            transition: all 0.3s;
        }
        
        select {
            flex: 1;
            min-width: 200px;
            background: white;
        }
        
        button {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            border: none;
            cursor: pointer;
            font-weight: 500;
            white-space: nowrap;
        }
        
        button:hover {
            transform: translateY(-1px);
            box-shadow: 0 4px 12px rgba(102, 126, 234, 0.4);
        }
        
        button:disabled {
            opacity: 0.6;
            cursor: not-allowed;
            transform: none;
            box-shadow: none;
        }
        
        #chat-container {
            flex: 1;
            min-height: 300px;
            overflow-y: auto;
            border: 1px solid #e0e0e0;
            border-radius: 10px;
            padding: 20px;
            margin-bottom: 20px;
            background: #fafafa;
            scroll-behavior: smooth;
        }
        
        .message {
            margin-bottom: 15px;
            padding: 12px 16px;
            border-radius: 10px;
            line-height: 1.6;
            animation: slideIn 0.3s ease-out;
            word-wrap: break-word;
        }
        
        @keyframes slideIn {
            from { opacity: 0; transform: translateY(10px); }
            to { opacity: 1; transform: translateY(0); }
        }
        
        .user-message {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            margin-left: 40px;
            border-bottom-right-radius: 4px;
        }
        
        .bot-message {
            background: white;
            margin-right: 40px;
            border: 1px solid #e0e0e0;
            border-bottom-left-radius: 4px;
        }
        
        .system-message {
            background: #fff3cd;
            color: #856404;
            font-style: italic;
            border-left: 4px solid #ffc107;
            text-align: center;
            margin: 10px 20px;
        }
        
        .input-section {
            display: flex;
            gap: 12px;
            margin-bottom: 15px;
        }
        
        #user-input {
            flex: 1;
            min-height: 50px;
            resize: vertical;
            font-family: inherit;
            font-size: 16px;  /* <-- Hier wird die Schriftgröße definiert */
            border-radius: 8px;
        }
        
        #send-btn {
            align-self: flex-end;
            height: 50px;
            min-width: 80px;
        }
        
        /* Scrollbar styling */
        #chat-container::-webkit-scrollbar {
            width: 8px;
        }
        
        #chat-container::-webkit-scrollbar-track {
            background: #f1f1f1;
            border-radius: 4px;
        }
        
        #chat-container::-webkit-scrollbar-thumb {
            background: #c1c1c1;
            border-radius: 4px;
        }
        
        #chat-container::-webkit-scrollbar-thumb:hover {
            background: #a8a8a8;
        }
        
        /* Markdown Styling */
        .message h1, .message h2, .message h3, .message h4, .message h5, .message h6 {
            margin: 16px 0 8px 0;
            font-weight: 600;
            line-height: 1.25;
        }
        
        .message h1 { font-size: 2em; border-bottom: 1px solid #eaecef; padding-bottom: 8px; }
        .message h2 { font-size: 1.5em; border-bottom: 1px solid #eaecef; padding-bottom: 8px; }
        .message h3 { font-size: 1.25em; }
        .message h4 { font-size: 1em; }
        .message h5 { font-size: 0.875em; }
        .message h6 { font-size: 0.85em; color: #6a737d; }
        
        .message p {
            margin: 8px 0;
            line-height: 1.6;
        }
        
        .message ul, .message ol {
            margin: 8px 0;
            padding-left: 20px;
        }
        
        .message li {
            margin: 4px 0;
        }
        
        .message blockquote {
            margin: 16px 0;
            padding: 0 16px;
            border-left: 4px solid #dfe2e5;
            color: #6a737d;
            background: #f6f8fa;
        }
        
        .message code {
            background: #f3f4f6;
            padding: 2px 4px;
            border-radius: 3px;
            font-family: 'SFMono-Regular', Consolas, 'Liberation Mono', Menlo, monospace;
            font-size: 0.85em;
        }
        
        .message pre {
            background: #f6f8fa;
            border: 1px solid #e1e4e8;
            border-radius: 6px;
            padding: 16px;
            overflow: auto;
            margin: 16px 0;
            line-height: 1.45;
        }
        
        .message pre code {
            background: transparent;
            border: none;
            padding: 0;
            font-size: 0.875em;
        }
        
        .message table {
            border-collapse: collapse;
            width: 100%;
            margin: 16px 0;
            border: 1px solid #e1e4e8;
        }
        
        .message th, .message td {
            border: 1px solid #e1e4e8;
            padding: 8px 12px;
            text-align: left;
        }
        
        .message th {
            background: #f6f8fa;
            font-weight: 600;
        }
        
        .message tbody tr:nth-child(even) {
            background: #f9f9f9;
        }
        
        .message img {
            max-width: 100%;
            height: auto;
            border-radius: 4px;
            margin: 8px 0;
        }
        
        .message a {
            color: #0366d6;
            text-decoration: none;
        }
        
        .message a:hover {
            text-decoration: underline;
        }
        
        .message hr {
            height: 0;
            margin: 24px 0;
            border: 0;
            border-top: 1px solid #e1e4e8;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>🦙 Ollama Chat (WebKit)</h1>
            <div class="status-indicator" id="status-indicator" title="Nicht verbunden"></div>
        </div>
        
        <div class="controls">
            <select id="llm-select">
                <option value="">Wähle ein LLM...</option>
            </select>
            <button id="check-connection">🔗 Verbindung prüfen</button>
            <button id="clear-chat">🗑️ Chat leeren</button>
            <button id="debug-test">🔧 Debug Test</button>
        </div>
        
        <div id="chat-container"></div>
        
        <div class="input-section">
            <textarea id="user-input" placeholder="Geben Sie Ihre Nachricht ein..." rows="3"></textarea>
            <button id="send-btn">📤 Senden</button>
        </div>
    </div>

    <script>
        const OLLAMA_BASE_URL = 'http://localhost:11434';
        
        console.log('🚀 WebKit Ollama Chat loaded');
        console.log('🔗 Target URL:', OLLAMA_BASE_URL);
        
        // DOM Elemente
        const chatContainer = document.getElementById('chat-container');
        const userInput = document.getElementById('user-input');
        const sendBtn = document.getElementById('send-btn');
        const llmSelect = document.getElementById('llm-select');
        const checkConnectionBtn = document.getElementById('check-connection');
        const clearChatBtn = document.getElementById('clear-chat');
        const debugTestBtn = document.getElementById('debug-test');
        const statusIndicator = document.getElementById('status-indicator');
        
        // State
        let contextTokens = [];
        let chatHistory = [];
        
        // Configure marked for GitHub-flavored markdown
        marked.setOptions({
            breaks: true,
            gfm: true,
            tables: true,
            sanitize: false,
            highlight: function(code, lang) {
                if (lang && hljs.getLanguage(lang)) {
                    try {
                        return hljs.highlight(code, { language: lang }).value;
                    } catch (err) {
                        console.warn('Highlight.js error:', err);
                    }
                }
                return hljs.highlightAuto(code).value;
            }
        });
        
        // Markdown rendering function
        function renderMarkdown(text) {
            try {
                return marked.parse(text);
            } catch (error) {
                console.error('Markdown parsing error:', error);
                return text; // Fallback to plain text
            }
        }

        // Event Listeners
        sendBtn.addEventListener('click', sendMessage);
        userInput.addEventListener('keypress', (e) => {
            if (e.key === 'Enter' && !e.shiftKey) {
                e.preventDefault();
                sendMessage();
            }
        });
        
        // Store input state for undo functionality
        userInput.addEventListener('input', (e) => {
            // Store the previous value before this change
            if (window.lastInputValue === undefined) {
                window.lastInputValue = '';
            }
        });
        
        // Store state before major changes
        userInput.addEventListener('focus', (e) => {
            window.lastInputValue = userInput.value;
        });
        
        checkConnectionBtn.addEventListener('click', checkConnection);
        clearChatBtn.addEventListener('click', clearChat);
        debugTestBtn.addEventListener('click', debugTest);

        function updateStatusIndicator(connected) {
            if (connected) {
                statusIndicator.classList.add('connected');
                statusIndicator.title = 'Mit Ollama verbunden';
            } else {
                statusIndicator.classList.remove('connected');
                statusIndicator.title = 'Nicht verbunden';
            }
        }

        function debugTest() {
            appendMessage('System', '🔧 Starte Debug-Test...');
            appendMessage('System', `📡 Test 1: Fetch zu ${OLLAMA_BASE_URL}/api/tags`);
            
            fetch(`${OLLAMA_BASE_URL}/api/tags`)
                .then(response => {
                    appendMessage('System', `✅ Test 1 OK: Status ${response.status}`);
                    return response.text();
                })
                .then(text => {
                    appendMessage('System', `📄 Antwort (erste 200 Zeichen): ${text.substring(0, 200)}...`);
                })
                .catch(error => {
                    appendMessage('System', `❌ Test 1 Fehler: ${error.message}`);
                    console.error('Debug Test Error:', error);
                });
        }

        async function loadLLMs() {
            try {
                const response = await fetch(`${OLLAMA_BASE_URL}/api/tags`);
                
                if (!response.ok) {
                    throw new Error(`HTTP ${response.status}: ${response.statusText}`);
                }
                
                const data = await response.json();
                const models = data.models || [];

                llmSelect.innerHTML = '<option value="">Wähle ein LLM...</option>';
                models.forEach(model => {
                    const option = document.createElement('option');
                    option.value = model.name;
                    option.textContent = `${model.name} (${(model.size / 1024 / 1024 / 1024).toFixed(1)} GB)`;
                    llmSelect.appendChild(option);
                });
                
                updateStatusIndicator(true);
            } catch (error) {
                console.error('Fehler beim Laden der LLMs:', error);
                appendMessage('System', `❌ Fehler beim Laden der LLMs: ${error.message}`);
                updateStatusIndicator(false);
            }
        }

        function appendMessage(sender, content) {
            const messageElement = document.createElement('div');
            messageElement.className = `message ${sender.toLowerCase()}-message`;
            
            const senderEmoji = {
                'User': '👤',
                'Bot': '🤖',
                'System': '⚙️'
            };
            
            let formattedContent;
            
            // Use markdown rendering for Bot messages, simple formatting for others
            if (sender === 'Bot') {
                formattedContent = renderMarkdown(content);
            } else {
                // Simple HTML formatting for User and System messages
                formattedContent = content
                    .replace(/\\*\\*(.*?)\\*\\*/g, '<strong>$1</strong>')
                    .replace(/\\*(.*?)\\*/g, '<em>$1</em>')
                    .replace(/`(.*?)`/g, '<code>$1</code>')
                    .replace(/\\n/g, '<br>');
            }
            
            messageElement.innerHTML = `<strong>${senderEmoji[sender]} ${sender}:</strong> ${formattedContent}`;
            
            chatContainer.appendChild(messageElement);
            chatContainer.scrollTop = chatContainer.scrollHeight;
            
            chatHistory.push({ sender, content, timestamp: new Date().toISOString() });
        }

        async function sendMessage() {
            const message = userInput.value.trim();
            if (!message || !llmSelect.value) {
                if (!message) {
                    appendMessage('System', '⚠️ Bitte geben Sie eine Nachricht ein.');
                } else {
                    appendMessage('System', '⚠️ Bitte wählen Sie ein LLM aus.');
                }
                return;
            }
            
            appendMessage('User', message);
            userInput.value = '';
            sendBtn.disabled = true;
            sendBtn.textContent = '⏳ Sende...';
            
            try {
                // Try MCP first, fall back to direct Ollama
                const mcpResponse = await sendViaMCP(message, llmSelect.value);
                if (mcpResponse) {
                    appendMessage('Bot', mcpResponse);
                    updateStatusIndicator(true);
                } else {
                    // Fallback to direct Ollama connection
                    await sendViaDirectOllama(message, llmSelect.value);
                }
            } catch (error) {
                // Check if this is a timeout error that should trigger fallback
                if (error.message && error.message.includes('MCP request timeout')) {
                    console.log('MCP timeout detected, falling back to direct Ollama');
                    try {
                        await sendViaDirectOllama(message, llmSelect.value);
                    } catch (ollamaError) {
                        appendMessage('System', `❌ Fehler: ${ollamaError.message}`);
                        updateStatusIndicator(false);
                    }
                } else {
                    appendMessage('System', `❌ Fehler: ${error.message}`);
                    updateStatusIndicator(false);
                }
            } finally {
                sendBtn.disabled = false;
                sendBtn.textContent = '📤 Senden';
            }
        }
        
        async function sendViaMCP(message, model) {
            try {
                // Create unique request ID to avoid conflicts
                const requestId = 'mcp_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9);
                
                // Send message through Swift MCP bridge
                const mcpMessage = {
                    requestId: requestId,
                    prompt: message,
                    model: model
                };
                
                // This will call the Swift handleSendMCPMessage method
                window.webkit.messageHandlers.sendMCPMessage.postMessage(mcpMessage);
                
                // Return a promise that resolves when handleMCPResponse is called
                return new Promise((resolve, reject) => {
                    // Store callback with unique ID
                    if (!window.mcpResponseCallbacks) {
                        window.mcpResponseCallbacks = {};
                    }
                    window.mcpResponseCallbacks[requestId] = { resolve, reject };
                    
                    // Timeout after 10 seconds (shorter timeout to fail faster)
                    setTimeout(() => {
                        if (window.mcpResponseCallbacks[requestId]) {
                            delete window.mcpResponseCallbacks[requestId];
                            reject(new Error('MCP request timeout - falling back to direct Ollama'));
                        }
                    }, 10000);
                });
            } catch (error) {
                console.log('MCP not available, using fallback:', error);
                return null;
            }
        }
        
        async function sendViaDirectOllama(message, model) {
            const response = await fetch(`${OLLAMA_BASE_URL}/api/generate`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    model: model,
                    prompt: message,
                    stream: false,
                    context: contextTokens
                })
            });
            
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}: ${response.statusText}`);
            }
            
            const data = await response.json();
            appendMessage('Bot', data.response || 'Keine Antwort erhalten.');
            
            if (data.context) {
                contextTokens = data.context;
            }
            
            updateStatusIndicator(true);
        }
        
        // Called by Swift when MCP response is received
        window.handleMCPResponse = function(requestId, response) {
            if (window.mcpResponseCallbacks && window.mcpResponseCallbacks[requestId]) {
                const callback = window.mcpResponseCallbacks[requestId];
                delete window.mcpResponseCallbacks[requestId];
                callback.resolve(response);
            } else {
                console.log('No callback found for MCP request:', requestId);
            }
        };
        
        // Called by Swift to update MCP server status
        window.updateMCPServers = function(servers) {
            console.log('MCP Servers updated:', servers);
            window.mcpServers = servers;
            
            // Update UI to show MCP server status
            const connectedServers = servers.filter(s => s.connected);
            if (connectedServers.length > 0) {
                appendMessage('System', `🔗 MCP: ${connectedServers.length} server(s) connected (${connectedServers.map(s => s.name).join(', ')})`);
            }
        };
        
        // Called by Swift to update available MCP tools
        window.updateMCPTools = function(tools) {
            console.log('MCP Tools updated:', tools);
            window.mcpTools = tools;
            
            if (tools.length > 0) {
                appendMessage('System', `🛠️ MCP: ${tools.length} tool(s) available from connected servers`);
            }
        };

        async function checkConnection() {
            checkConnectionBtn.disabled = true;
            checkConnectionBtn.textContent = '🔄 Prüfe...';
            
            try {
                const response = await fetch(`${OLLAMA_BASE_URL}/api/tags`);
                if (!response.ok) {
                    throw new Error(`HTTP ${response.status}: ${response.statusText}`);
                }
                const data = await response.json();
                updateStatusIndicator(true);
                await loadLLMs();
            } catch (error) {
                appendMessage('System', `❌ Verbindungsfehler: ${error.message}`);
                updateStatusIndicator(false);
            } finally {
                checkConnectionBtn.disabled = false;
                checkConnectionBtn.textContent = '🔗 Verbindung prüfen';
            }
        }

        function clearChat() {
            chatContainer.innerHTML = '';
            chatHistory = [];
            contextTokens = [];
        }

        // Initialisierung
        document.addEventListener('DOMContentLoaded', function() {
            console.log('🎯 DOM Content Loaded');
            
            // Kurze Verzögerung für WebKit
            setTimeout(() => {
                loadLLMs();
                initializeMCP();
            }, 100);
        });
        
        function initializeMCP() {
            try {
                // Request MCP server status from Swift
                window.webkit.messageHandlers.getMCPServers.postMessage({});
                
                // Request available MCP tools
                window.webkit.messageHandlers.getMCPTools.postMessage({});
                
                console.log('🔧 MCP initialization requested');
            } catch (error) {
                console.log('MCP not available:', error);
            }
        }
        
        // Fallback für den Fall, dass DOMContentLoaded bereits gefeuert wurde
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', initializeApp);
        } else {
            initializeApp();
        }
        
        function initializeApp() {
            console.log('🎯 Initialize App');
            if (chatContainer) {
                setTimeout(() => {
                    loadLLMs();
                }, 100);
            }
        }
    </script>
</body>
</html>
""";
        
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
    
    func createCustomAppIcon() {
        let iconSize = NSSize(width: 512, height: 512)
        let icon = NSImage(size: iconSize)
        
        icon.lockFocus()
        
        // Dunkler Hintergrund mit Gradient
        let gradient = NSGradient(colors: [
            NSColor(red: 0.2, green: 0.2, blue: 0.3, alpha: 1.0),
            NSColor(red: 0.1, green: 0.1, blue: 0.2, alpha: 1.0)
        ])
        gradient?.draw(in: NSRect(origin: .zero, size: iconSize), angle: 45)
        
        // Abgerundete Ecken
        let path = NSBezierPath(roundedRect: NSRect(origin: .zero, size: iconSize), xRadius: 64, yRadius: 64)
        path.addClip()
        
        // Lama Emoji als Text rendern
        let llamaText = "🦙"
        let fontSize: CGFloat = 280
        let font = NSFont.systemFont(ofSize: fontSize)
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        
        let attributedString = NSAttributedString(string: llamaText, attributes: attributes)
        let textSize = attributedString.size()
        
        // Text zentrieren
        let textRect = NSRect(
            x: (iconSize.width - textSize.width) / 2,
            y: (iconSize.height - textSize.height) / 2 + 20, // Leicht nach oben verschieben
            width: textSize.width,
            height: textSize.height
        )
        
        attributedString.draw(in: textRect)
        
        // Subtiler Schatten/Glow Effekt
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.white.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        
        // Nochmal das Lama mit Schatten zeichnen
        let shadowAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .shadow: shadow
        ]
        
        let shadowAttributedString = NSAttributedString(string: llamaText, attributes: shadowAttributes)
        shadowAttributedString.draw(in: textRect)
        
        icon.unlockFocus()
        
        NSApp.applicationIconImage = icon
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
    
    // MARK: - WKNavigationDelegate
    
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
    
    // MARK: - WKUIDelegate
    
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
    
    // MARK: - WKScriptMessageHandler
    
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
        let tools = await mcpServiceManager?.getAvailableTools() ?? []
        let toolData = tools.map { tool in
            [
                "name": tool.name,
                "description": tool.description ?? "",
                "server": tool.server ?? ""
            ]
        }
        
        let jsonData = try? JSONSerialization.data(withJSONObject: toolData)
        let jsonString = String(data: jsonData ?? Data(), encoding: .utf8) ?? "[]"
        
        webView.evaluateJavaScript("window.updateMCPTools(\(jsonString));") { _, error in
            if let error = error {
                print("Error updating MCP tools: \(error)")
            }
        }
    }
    
    // MARK: - MCPServiceManagerDelegate
    
    func mcpServiceManager(_ manager: MCPServiceManager, didConnectServer serverName: String) {
        print("✅ MCP Server connected: \(serverName)")
        Task {
            await handleGetMCPServers() // Update UI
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

// MARK: - MCP Service Manager

protocol MCPServiceManagerDelegate: AnyObject {
    func mcpServiceManager(_ manager: MCPServiceManager, didConnectServer serverName: String)
    func mcpServiceManager(_ manager: MCPServiceManager, didDisconnectServer serverName: String, error: Error?)
}

struct MCPToolInfo {
    let name: String
    let description: String?
    let server: String?
}

class MCPServiceManager: ObservableObject {
    weak var delegate: MCPServiceManagerDelegate?
    private var mcpClients: [String: MCPClient] = [:]
    private var configManager = MCPConfigManager()
    private var servers: [MCPServerConfig] = []
    
    @Published var connectionStatus: [String: Bool] = [:]
    
    deinit {
        // Note: Cannot call async methods in deinit, cleanup will happen in applicationWillTerminate
    }
    
    func initializeMCPClients() async {
        do {
            servers = try configManager.loadMCPServers()
            print("🔧 Loaded \(servers.count) MCP servers from config")
            
            // Initialize real MCP client connections
            for server in servers where server.enabled {
                print("🚀 Connecting to MCP server: \(server.name)")
                
                let client = MCPClient(serverConfig: server)
                mcpClients[server.name] = client
                
                // Try connecting with retry logic
                var retryCount = 0
                let maxRetries = 3
                var lastError: Error?
                
                while retryCount < maxRetries {
                    do {
                        try await client.connect()
                        await MainActor.run {
                            connectionStatus[server.name] = true
                        }
                        delegate?.mcpServiceManager(self, didConnectServer: server.name)
                        print("✅ Connected to MCP server: \(server.name)")
                        break // Success, exit retry loop
                    } catch {
                        lastError = error
                        retryCount += 1
                        print("❌ Failed to connect to MCP server \(server.name) (attempt \(retryCount)/\(maxRetries)): \(error)")
                        
                        if retryCount < maxRetries {
                            // Wait before retrying (exponential backoff)
                            let delay = pow(2.0, Double(retryCount)) // 2, 4, 8 seconds
                            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        } else {
                            // Max retries reached
                            await MainActor.run {
                                connectionStatus[server.name] = false
                            }
                            delegate?.mcpServiceManager(self, didDisconnectServer: server.name, error: lastError)
                        }
                    }
                }
            }
            
            let connectedCount = connectionStatus.values.filter { $0 }.count
            print("✅ MCP Service Manager initialized with \(connectedCount)/\(servers.count) connections")
        } catch {
            print("❌ Error loading MCP servers: \(error)")
        }
    }
    
    func getAvailableServers() -> [MCPServerConfig] {
        return servers
    }
    
    func isServerConnected(_ serverName: String) -> Bool {
        return connectionStatus[serverName] ?? false
    }
    
    func sendMessage(prompt: String, model: String) async -> String? {
        print("🔧 MCPServiceManager.sendMessage called with prompt: \(prompt.prefix(50))...")
        
        // Check if any MCP servers are connected
        let connectedServers = connectionStatus.filter { $0.value }.map { $0.key }
        
        if connectedServers.isEmpty {
            print("⚠️ No MCP servers connected - falling back to direct Ollama")
            // Return nil to trigger JavaScript fallback to direct Ollama
            return nil
        }
        
        print("✅ Found \(connectedServers.count) connected MCP server(s): \(connectedServers.joined(separator: ", "))")
        
        // Try to use Ollama MCP server first for generate functionality
        if let ollamaClient = mcpClients["ollama"], connectionStatus["ollama"] == true {
            do {
                return try await callOllamaGenerate(client: ollamaClient, prompt: prompt, model: model)
            } catch {
                print("❌ Error calling Ollama MCP server: \(error) - falling back to direct Ollama")
                // Return nil to trigger JavaScript fallback to direct Ollama
                return nil
            }
        }
        
        // If no Ollama MCP server but other servers available
        if !connectedServers.isEmpty {
            print("✅ Other MCP servers connected: \(connectedServers.joined(separator: ", ")) - but no Ollama MCP, falling back to direct Ollama for chat")
            // Return nil to trigger direct Ollama fallback for chat while keeping other MCP servers available
            return nil
        }
        
        // Final fallback
        print("⚠️ No functional MCP integration - falling back to direct Ollama")
        return nil
    }
    
    func getAvailableTools() async -> [MCPToolInfo] {
        var allTools: [MCPToolInfo] = []
        
        for (serverName, client) in mcpClients {
            if connectionStatus[serverName] == true {
                do {
                    let tools = try await client.listTools()
                    for tool in tools {
                        allTools.append(MCPToolInfo(
                            name: tool.name,
                            description: tool.description,
                            server: serverName
                        ))
                    }
                } catch {
                    print("❌ Error getting tools from \(serverName): \(error)")
                }
            }
        }
        
        return allTools
    }
    
    private func callOllamaGenerate(client: MCPClient, prompt: String, model: String) async throws -> String {
        // Use MCP tool calling to interact with Ollama
        let result = try await client.callTool(
            name: "generate", 
            arguments: [
                "model": model,
                "prompt": prompt,
                "stream": false
            ]
        )
        
        // Parse the result and extract the response
        if let content = result.content?.first?.text {
            return content
        } else {
            throw MCPError.invalidResponse
        }
    }
    
    func disconnectAll() {
        for (serverName, client) in mcpClients {
            client.disconnect()
            Task { @MainActor in
                connectionStatus[serverName] = false
            }
            delegate?.mcpServiceManager(self, didDisconnectServer: serverName, error: nil)
        }
        mcpClients.removeAll()
    }
}

// MARK: - Settings Window Controller

class SettingsWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private var mcpConfigManager = MCPConfigManager()
    private var servers: [MCPServerConfig] = []
    private var tableView: NSTableView!
    private var configPathField: NSTextField!
    private var statusLabel: NSTextField!
    
    override func loadWindow() {
        let settingsRect = NSRect(x: 0, y: 0, width: 600, height: 500)
        let settingsWindow = NSWindow(
            contentRect: settingsRect,
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        
        settingsWindow.title = "Settings"
        settingsWindow.level = .floating
        settingsWindow.delegate = self
        self.window = settingsWindow
        
        setupSettingsContent()
        loadMCPServers()
    }
    
    private func setupSettingsContent() {
        guard let window = window else { return }
        
        let contentView = NSView(frame: window.contentRect(forFrameRect: window.frame))
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        
        // Title label
        let titleLabel = NSTextField(labelWithString: "MCP Server Configuration")
        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.frame = NSRect(x: 20, y: 450, width: 560, height: 25)
        contentView.addSubview(titleLabel)
        
        // Description label
        let descLabel = NSTextField(labelWithString: "Manage Model Context Protocol (MCP) servers for enhanced AI capabilities.")
        descLabel.font = NSFont.systemFont(ofSize: 12)
        descLabel.textColor = NSColor.secondaryLabelColor
        descLabel.frame = NSRect(x: 20, y: 425, width: 560, height: 20)
        contentView.addSubview(descLabel)
        
        // Config file path label
        let configPathLabel = NSTextField(labelWithString: "Configuration File:")
        configPathLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        configPathLabel.frame = NSRect(x: 20, y: 390, width: 120, height: 20)
        contentView.addSubview(configPathLabel)
        
        // Config file path field
        configPathField = NSTextField()
        configPathField.stringValue = mcpConfigManager.getCurrentConfigPath()
        configPathField.isEditable = false
        configPathField.backgroundColor = NSColor.controlBackgroundColor
        configPathField.frame = NSRect(x: 145, y: 388, width: 350, height: 22)
        contentView.addSubview(configPathField)
        
        // Browse button
        let browseButton = NSButton(title: "Browse...", target: self, action: #selector(browseConfigFile))
        browseButton.frame = NSRect(x: 505, y: 386, width: 75, height: 25)
        contentView.addSubview(browseButton)
        
        // Edit config button
        let editButton = NSButton(title: "Edit Config", target: self, action: #selector(editConfigFile))
        editButton.frame = NSRect(x: 20, y: 350, width: 100, height: 25)
        contentView.addSubview(editButton)
        
        // Reload config button
        let reloadButton = NSButton(title: "Reload Config", target: self, action: #selector(reloadConfigFile))
        reloadButton.frame = NSRect(x: 130, y: 350, width: 110, height: 25)
        contentView.addSubview(reloadButton)
        
        // Server list label
        let serverListLabel = NSTextField(labelWithString: "Available MCP Servers:")
        serverListLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        serverListLabel.frame = NSRect(x: 20, y: 310, width: 200, height: 20)
        contentView.addSubview(serverListLabel)
        
        // Server table view
        let scrollView = NSScrollView(frame: NSRect(x: 20, y: 80, width: 560, height: 220))
        tableView = NSTableView()
        
        // Configure table columns
        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "Server Name"
        nameColumn.width = 150
        tableView.addTableColumn(nameColumn)
        
        let statusColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("status"))
        statusColumn.title = "Status"
        statusColumn.width = 100
        tableView.addTableColumn(statusColumn)
        
        let commandColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("command"))
        commandColumn.title = "Command"
        commandColumn.width = 300
        tableView.addTableColumn(commandColumn)
        
        tableView.headerView?.wantsLayer = true
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.dataSource = self
        tableView.delegate = self
        
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        contentView.addSubview(scrollView)
        
        // Status label
        statusLabel = NSTextField(labelWithString: "Ready to configure MCP servers")
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = NSColor.secondaryLabelColor
        statusLabel.frame = NSRect(x: 20, y: 50, width: 400, height: 20)
        contentView.addSubview(statusLabel)
        
        // Close button
        let closeButton = NSButton(title: "Close", target: self, action: #selector(closeSettings))
        closeButton.frame = NSRect(x: 505, y: 20, width: 75, height: 25)
        contentView.addSubview(closeButton)
        
        window.contentView = contentView
    }
    
    private func loadMCPServers() {
        do {
            servers = try mcpConfigManager.loadMCPServers()
            DispatchQueue.main.async {
                self.tableView.reloadData()
                self.statusLabel.stringValue = "Loaded \(self.servers.count) MCP servers"
            }
        } catch {
            DispatchQueue.main.async {
                self.statusLabel.stringValue = "Error loading config: \(error.localizedDescription)"
            }
        }
    }
    
    // MARK: - Button Actions
    
    @objc private func browseConfigFile() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Select MCP Configuration File"
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        
        if openPanel.runModal() == .OK {
            if let url = openPanel.url {
                mcpConfigManager.setConfigPath(url.path)
                configPathField.stringValue = url.path
                loadMCPServers()
            }
        }
    }
    
    @objc private func editConfigFile() {
        let configPath = mcpConfigManager.getCurrentConfigPath()
        let configURL = URL(fileURLWithPath: configPath)
        NSWorkspace.shared.open(configURL)
    }
    
    @objc private func reloadConfigFile() {
        loadMCPServers()
    }
    
    @objc private func closeSettings() {
        window?.close()
    }
    
    // MARK: - NSTableViewDataSource
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return servers.count
    }
    
    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard row < servers.count else { return nil }
        let server = servers[row]
        
        switch tableColumn?.identifier.rawValue {
        case "name":
            return server.name
        case "status":
            return server.enabled ? "Enabled" : "Disabled"
        case "command":
            let fullCommand = ([server.command] + server.args).joined(separator: " ")
            return fullCommand
        default:
            return nil
        }
    }
    
    // MARK: - NSWindowDelegate
    
    func windowWillClose(_ notification: Notification) {
        // Clean up references to prevent crashes
        tableView.dataSource = nil
        tableView.delegate = nil
    }
}

// MARK: - MCP Configuration Manager

class MCPConfigManager {
    private var configPath: String?
    
    func getCurrentConfigPath() -> String {
        if let customPath = configPath {
            return customPath
        }
        
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let standardConfigPath = homeDir.appendingPathComponent(".config/claude/claude_desktop_config.json")
        
        // Check if file exists in standard location
        if FileManager.default.fileExists(atPath: standardConfigPath.path) {
            return standardConfigPath.path
        }
        
        // Use absolute path to project directory as fallback
        let projectConfigPath = "/Users/aaron/Projects/HTML-Client/claude_desktop_config.json"
        if FileManager.default.fileExists(atPath: projectConfigPath) {
            return projectConfigPath
        }
        
        // Final fallback to current directory
        let currentDirConfig = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("claude_desktop_config.json")
        return currentDirConfig.path
    }
    
    func setConfigPath(_ path: String) {
        configPath = path
    }
    
    func loadMCPServers() throws -> [MCPServerConfig] {
        let configPath = getCurrentConfigPath()
        let configURL = URL(fileURLWithPath: configPath)
        
        guard FileManager.default.fileExists(atPath: configPath) else {
            throw MCPError(code: -1, message: "Config file not found at: \(configPath)")
        }
        
        let configData = try Data(contentsOf: configURL)
        let jsonObject = try JSONSerialization.jsonObject(with: configData, options: [])
        
        guard let configDict = jsonObject as? [String: Any],
              let mcpServersDict = configDict["mcpServers"] as? [String: Any] else {
            throw MCPError(code: -2, message: "Invalid config format - missing mcpServers")
        }
        
        var servers: [MCPServerConfig] = []
        
        for (serverName, serverData) in mcpServersDict {
            guard let serverDict = serverData as? [String: Any] else { continue }
            
            let command = serverDict["command"] as? String ?? ""
            let args = serverDict["args"] as? [String] ?? []
            let enabled = serverDict["enabled"] as? Bool ?? true
            
            let server = MCPServerConfig(
                name: serverName,
                command: command,
                args: args,
                enabled: enabled
            )
            servers.append(server)
        }
        
        return servers
    }
}

// MARK: - MCP (Model Context Protocol) Implementation

// MARK: - MCP Data Models

// Simplified MCP Message structure for easier JSON handling
struct MCPMessage: Codable {
    let jsonrpc: String
    let id: String?
    let method: String?
    let params: MCPParams?
    let result: MCPResult?
    let error: MCPError?
    
    init(id: String? = nil, method: String, params: MCPParams? = nil) {
        self.jsonrpc = "2.0"
        self.id = id
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }
    
    init(id: String, result: MCPResult) {
        self.jsonrpc = "2.0"
        self.id = id
        self.method = nil
        self.params = nil
        self.result = result
        self.error = nil
    }
    
    init(id: String?, error: MCPError) {
        self.jsonrpc = "2.0"
        self.id = id
        self.method = nil
        self.params = nil
        self.result = nil
        self.error = error
    }
}

// Flexible parameter structure
struct MCPParams: Codable {
    var protocolVersion: String?
    var capabilities: MCPCapabilities?
    var clientInfo: MCPClientInfo?
    
    // Generic storage for other parameters
    private var storage: [String: String] = [:]
    
    enum CodingKeys: CodingKey {
        case protocolVersion, capabilities, clientInfo
        case custom(String)
        
        var stringValue: String {
            switch self {
            case .protocolVersion: return "protocolVersion"
            case .capabilities: return "capabilities"
            case .clientInfo: return "clientInfo"
            case .custom(let key): return key
            }
        }
        
        init?(stringValue: String) {
            switch stringValue {
            case "protocolVersion": self = .protocolVersion
            case "capabilities": self = .capabilities
            case "clientInfo": self = .clientInfo
            default: self = .custom(stringValue)
            }
        }
        
        var intValue: Int? { nil }
        init?(intValue: Int) { nil }
    }
    
    init() {}
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        protocolVersion = try container.decodeIfPresent(String.self, forKey: .protocolVersion)
        capabilities = try container.decodeIfPresent(MCPCapabilities.self, forKey: .capabilities)
        clientInfo = try container.decodeIfPresent(MCPClientInfo.self, forKey: .clientInfo)
        
        // Store any other keys
        for key in container.allKeys {
            if case .custom(let keyName) = key {
                storage[keyName] = try container.decodeIfPresent(String.self, forKey: key) ?? ""
            }
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(protocolVersion, forKey: .protocolVersion)
        try container.encodeIfPresent(capabilities, forKey: .capabilities)
        try container.encodeIfPresent(clientInfo, forKey: .clientInfo)
        
        for (key, value) in storage {
            try container.encode(value, forKey: .custom(key))
        }
    }
}

struct MCPCapabilities: Codable {
    let prompts: [String]?
    let resources: [String]?
    let tools: [String]?
    
    init(prompts: [String]? = [], resources: [String]? = [], tools: [String]? = []) {
        self.prompts = prompts
        self.resources = resources
        self.tools = tools
    }
}

struct MCPClientInfo: Codable {
    let name: String
    let version: String
}

struct MCPContent: Codable {
    let type: String
    let text: String?
    let data: String?
}

struct MCPResult: Codable {
    let protocolVersion: String?
    let capabilities: MCPCapabilities?
    let serverInfo: MCPServerInfo?
    let prompts: [MCPPrompt]?
    let resources: [MCPResource]?
    let tools: [MCPTool]?
    let content: [MCPContent]?
    
    enum CodingKeys: String, CodingKey {
        case protocolVersion, capabilities, serverInfo, prompts, resources, tools, content
    }
}

struct MCPServerInfo: Codable {
    let name: String
    let version: String
}

struct MCPPrompt: Codable {
    let name: String
    let description: String?
}

struct MCPResource: Codable {
    let uri: String
    let name: String
    let description: String?
    let mimeType: String?
}

struct MCPTool: Codable {
    let name: String
    let description: String?
    let inputSchema: [String: String]?
}

struct MCPError: Codable, Error {
    let code: Int
    let message: String
    let data: String?
    
    // Standard MCP error codes
    static let parseError = MCPError(code: -32700, message: "Parse error")
    static let invalidRequest = MCPError(code: -32600, message: "Invalid Request")
    static let methodNotFound = MCPError(code: -32601, message: "Method not found")
    static let invalidParams = MCPError(code: -32602, message: "Invalid params")
    static let internalError = MCPError(code: -32603, message: "Internal error")
    static let serverError = MCPError(code: -32000, message: "Server error")
    static let timeout = MCPError(code: -32001, message: "Connection timeout")
    static let invalidResponse = MCPError(code: -32002, message: "Invalid response")
    
    init(code: Int, message: String, data: String? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }
}

struct MCPServerConfig: Codable, Identifiable {
    var id = UUID()
    var name: String
    var command: String
    var args: [String]
    var enabled: Bool = true
    var capabilities: [String] = ["text"]
    
    enum CodingKeys: String, CodingKey {
        case name, command, args, enabled, capabilities
    }
}

// MARK: - MCP Client Implementation

class MCPClient: ObservableObject {
    private var process: Process?
    private var inputPipe: Pipe?
    private var outputPipe: Pipe?
    private var isConnected = false
    private let serverConfig: MCPServerConfig
    private var messageHandlers: [String: (MCPMessage) -> Void] = [:]
    private var pendingRequests: [String: (Result<MCPMessage, Error>) -> Void] = [:]
    private var processMonitorTask: Task<Void, Never>?
    
    @Published var connectionStatus: String = "Disconnected"
    @Published var lastError: String?
    
    init(serverConfig: MCPServerConfig) {
        self.serverConfig = serverConfig
    }
    
    deinit {
        // Cancel monitoring task and terminate process
        processMonitorTask?.cancel()
        process?.terminate()
    }
    
    func connect() async throws {
        guard !isConnected else { return }
        
        await MainActor.run {
            connectionStatus = "Connecting..."
        }
        
        // Setup process for MCP server
        process = Process()
        process?.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        
        var arguments = [serverConfig.command]
        arguments.append(contentsOf: serverConfig.args)
        process?.arguments = arguments
        
        // Setup pipes for communication
        inputPipe = Pipe()
        outputPipe = Pipe()
        
        process?.standardInput = inputPipe
        process?.standardOutput = outputPipe
        process?.standardError = Pipe() // Capture errors
        
        do {
            try process?.run()
            isConnected = true
            
            await MainActor.run {
                connectionStatus = "Connected"
            }
            
            // Start reading messages
            startReading()
            
            // Start process monitoring
            startProcessMonitoring()
            
            // Send initialization with timeout
            try await withTimeout(seconds: 10) {
                try await self.initialize()
            }
            
        } catch {
            cleanup()
            await MainActor.run {
                connectionStatus = "Failed"
                lastError = error.localizedDescription
            }
            throw error
        }
    }
    
    private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                return try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw MCPError.timeout
            }
            
            guard let result = try await group.next() else {
                throw MCPError.timeout
            }
            
            group.cancelAll()
            return result
        }
    }
    
    private func startProcessMonitoring() {
        guard let process = process else { return }
        
        processMonitorTask = Task {
            // Monitor process state
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    // Wait for process termination
                    process.waitUntilExit()
                    await MainActor.run {
                        if self.isConnected {
                            self.connectionStatus = "Process Terminated"
                            self.lastError = "MCP server process terminated unexpectedly"
                            self.isConnected = false
                            print("❌ MCP server process \(self.serverConfig.name) terminated unexpectedly")
                        }
                    }
                }
            }
        }
    }
    
    private func cleanup() {
        processMonitorTask?.cancel()
        process?.terminate()
        process = nil
        inputPipe = nil
        outputPipe = nil
        isConnected = false
        pendingRequests.removeAll()
    }
    
    func disconnect() {
        guard isConnected else { return }
        
        cleanup()
        Task { @MainActor in
            connectionStatus = "Disconnected"
        }
    }
    
    private func initialize() async throws {
        var params = MCPParams()
        params.protocolVersion = "2024-11-05"
        params.capabilities = MCPCapabilities()
        params.clientInfo = MCPClientInfo(name: "OllamaChat", version: "0.8.0")
        
        let initMessage = MCPMessage(
            id: UUID().uuidString,
            method: "initialize",
            params: params
        )
        
        _ = try await sendMessage(initMessage)
    }
    
    func sendMessage(_ message: MCPMessage) async throws -> MCPMessage {
        guard let inputPipe = inputPipe, isConnected else {
            throw MCPError.serverError
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let encoder = JSONEncoder()
                let messageData = try encoder.encode(message)
                
                // Add newline for JSONRPC over stdio
                var dataWithNewline = messageData
                dataWithNewline.append("\n".data(using: .utf8)!)
                
                if let messageId = message.id {
                    pendingRequests[messageId] = { result in
                        continuation.resume(with: result)
                    }
                }
                
                inputPipe.fileHandleForWriting.write(dataWithNewline)
                
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    
    private func startReading() {
        guard let outputPipe = outputPipe else { return }
        
        outputPipe.fileHandleForReading.readabilityHandler = { fileHandle in
            let data = fileHandle.availableData
            guard !data.isEmpty else { return }
            
            if let jsonString = String(data: data, encoding: .utf8) {
                // Split by newlines for multiple messages
                let lines = jsonString.components(separatedBy: .newlines)
                for line in lines {
                    guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                    Task { @MainActor in
                        self.handleIncomingMessage(line)
                    }
                }
            }
        }
    }
    
    private func handleIncomingMessage(_ jsonString: String) {
        do {
            let data = jsonString.data(using: .utf8)!
            let message = try JSONDecoder().decode(MCPMessage.self, from: data)
            
            // Handle response to pending request
            if let messageId = message.id,
               let handler = pendingRequests.removeValue(forKey: messageId) {
                if let error = message.error {
                    handler(.failure(error))
                } else {
                    handler(.success(message))
                }
                return
            }
            
            // Handle server-initiated messages (notifications)
            if let method = message.method {
                messageHandlers[method]?(message)
            }
            
        } catch {
            print("Error decoding MCP message: \(error)")
            Task { @MainActor in
                lastError = "Message decode error: \(error.localizedDescription)"
            }
        }
    }
    
    // High-level API methods
    func listPrompts() async throws -> [MCPPrompt] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "prompts/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.prompts ?? []
    }
    
    func listResources() async throws -> [MCPResource] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "resources/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.resources ?? []
    }
    
    func listTools() async throws -> [MCPTool] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "tools/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.tools ?? []
    }
    
    func callTool(name: String, arguments: [String: Any] = [:]) async throws -> MCPResult {
        // Create tool call message manually as JSON
        let toolCallMessage: [String: Any] = [
            "jsonrpc": "2.0",
            "id": UUID().uuidString,
            "method": "tools/call",
            "params": [
                "name": name,
                "arguments": arguments
            ]
        ]
        
        // Convert to JSON and send via pipe
        guard let inputPipe = inputPipe, isConnected else {
            throw MCPError.serverError
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let jsonData = try JSONSerialization.data(withJSONObject: toolCallMessage)
                var messageData = jsonData
                messageData.append("\n".data(using: .utf8)!)
                
                inputPipe.fileHandleForWriting.write(messageData)
                
                // Store continuation for response handling
                let requestId = toolCallMessage["id"] as! String
                pendingRequests[requestId] = { result in
                    switch result {
                    case .success(let response):
                        if let result = response.result {
                            continuation.resume(returning: result)
                        } else {
                            continuation.resume(throwing: MCPError.invalidResponse)
                        }
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
                
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

// MARK: - App Entry Point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
