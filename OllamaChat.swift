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
        userContentController.add(self, name: "callMCPTool")
        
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
        print("🚀 setupMCPServices() called")
        mcpServiceManager = MCPServiceManager()
        mcpServiceManager?.delegate = self
        
        // Initialize MCP clients asynchronously
        Task {
            print("🚀 Starting MCP client initialization...")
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
                let defaultModel = null;
                
                models.forEach(model => {
                    const option = document.createElement('option');
                    option.value = model.name;
                    option.textContent = `${model.name} (${(model.size / 1024 / 1024 / 1024).toFixed(1)} GB)`;
                    llmSelect.appendChild(option);
                    
                    // Auto-select llama3.2 or similar model as default
                    if (model.name.includes('llama3.2') ||
                        model.name.includes('llama4') ||
                        model.name.includes('llama') && !defaultModel) {
                        defaultModel = model.name;
                    }
                });
                
                // Auto-select the default model if found
                if (defaultModel) {
                    llmSelect.value = defaultModel;
                    console.log(`🤖 Auto-selected default LLM: ${defaultModel}`);
                } else if (models.length > 0) {
                    // Fallback to first available model
                    llmSelect.value = models[0].name;
                    console.log(`🤖 Auto-selected first available LLM: ${models[0].name}`);
                }
                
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
            if (!message) {
                appendMessage('System', '⚠️ Bitte geben Sie eine Nachricht ein.');
                return;
            }
            
            // Check if LLM is selected, if not, show available models
            if (!llmSelect.value) {
                appendMessage('System', '⚠️ Bitte wählen Sie zuerst ein LLM aus der Liste aus.');
                // Try to load models if not already loaded
                if (llmSelect.options.length <= 1) {
                    appendMessage('System', '🔄 Lade verfügbare LLM-Modelle...');
                    await loadLLMs();
                }
                return;
            }
            
            appendMessage('User', message);
            userInput.value = '';
            sendBtn.disabled = true;
            sendBtn.textContent = '⏳ Sende...';
            
            try {
                // Always try direct Ollama with MCP tools integrated
                await sendViaDirectOllama(message, llmSelect.value);
            } catch (error) {
                appendMessage('System', `❌ Fehler: ${error.message}`);
                updateStatusIndicator(false);
            } finally {
                sendBtn.disabled = false;
                sendBtn.textContent = '📤 Senden';
            }
        }
        
        // MCP integration is now handled directly in sendViaDirectOllama
        // This function is kept for compatibility but no longer used
        async function sendViaMCP(message, model) {
            console.log('sendViaMCP called but deprecated - using direct Ollama with MCP tools');
            return null;
        }
        
        async function sendViaDirectOllama(message, model) {
            // Wait for MCP tools to be loaded before building system prompt
            await waitForMCPToolsToLoad();
            
            // Build system prompt with available MCP tools
            let systemPrompt = buildSystemPromptWithMCPTools();
            let fullPrompt = systemPrompt ? `${systemPrompt}\n\nUser: ${message}` : message;
            
            // Debug: Log the system prompt to verify MCP tools are included
            if (systemPrompt) {
                console.log('🛠️ System prompt with MCP tools:', systemPrompt.substring(0, 200) + '...');
            } else {
                console.log('⚠️ No MCP tools available for system prompt');
            }
            
            const response = await fetch(`${OLLAMA_BASE_URL}/api/generate`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    model: model,
                    prompt: fullPrompt,
                    stream: false,
                    context: contextTokens
                })
            });
            
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}: ${response.statusText}`);
            }
            
            const data = await response.json();
            let botResponse = data.response || 'Keine Antwort erhalten.';
            
            // Check if the response contains tool calls
            botResponse = await processPotentialToolCalls(botResponse);
            
            appendMessage('Bot', botResponse);
            
            if (data.context) {
                contextTokens = data.context;
            }
            
            updateStatusIndicator(true);
        }
        
        function buildSystemPromptWithMCPTools() {
            console.log('🔧 Building system prompt with MCP tools...');
            console.log('🔧 window.mcpTools:', window.mcpTools);
            console.log('🔧 window.mcpToolsLoaded:', window.mcpToolsLoaded);
            
            if (!window.mcpTools || window.mcpTools.length === 0) {
                console.log('⚠️ No MCP tools available for system prompt');
                return null;
            }
            
            console.log(`✅ Building system prompt with ${window.mcpTools.length} MCP tools`);
            
            let systemPrompt = `You are a helpful AI assistant with access to filesystem tools. You can read, write, and manage files and directories to help users with their tasks.

CRITICAL: When you need to use a tool, you MUST use this EXACT format (all on one line, no line breaks):

<tool_call><tool_name>TOOL_NAME</tool_name><arguments>{"param1": "value1", "param2": "value2"}</arguments></tool_call>

PARAMETER RULES:
- Use ONLY the parameters that are required or explicitly needed
- For numeric parameters like "head" or "tail", use numbers (e.g., 10) NOT strings (e.g., "10")
- Omit optional parameters unless specifically requested
- For read_file: only include "path" parameter unless head/tail limits are needed

EXAMPLES:
- Read entire file: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "/path/to/file.txt"}</arguments></tool_call>
- Read first 10 lines: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "/path/to/file.txt", "head": 10}</arguments></tool_call>
- List directory: <tool_call><tool_name>list_directory</tool_name><arguments>{"path": "."}</arguments></tool_call>

DO NOT output the tool name and JSON separately. DO NOT use line breaks inside the tool_call tags.

Available filesystem tools:
`;
            
            for (const tool of window.mcpTools) {
                const toolDescription = `- **${tool.name}**: ${tool.description || 'No description available'}`;
                systemPrompt += `\n${toolDescription}`;
                console.log(`🛠️ Added tool to system prompt: ${tool.name} from ${tool.server}`);
            }
            
            systemPrompt += `

IMPORTANT RULES:
- Be conversational and helpful in all responses
- When users ask about files or directories, use the tools to help them
- Use the EXACT XML format shown above - no line breaks inside tool_call tags
- After using a tool, explain what you found in a natural way
- For general questions not involving files, respond normally without tools

Examples:
- User: "read file test.txt" → You: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "test.txt"}</arguments></tool_call>
- User: "list files in this directory" → You: <tool_call><tool_name>list_directory</tool_name><arguments>{"path": "."}</arguments></tool_call>
- User: "what's the weather?" → You: I don't have access to weather information, but I can help you with file operations.

REMEMBER: Always use the complete XML format on a single line when calling tools!`;
            
            console.log('✅ System prompt built successfully with MCP tools');
            return systemPrompt;
        }
        
        async function processPotentialToolCalls(response) {
            // Check if response contains tool calls
            const toolCallRegex = /<tool_call>\\s*<tool_name>(.*?)<\\/tool_name>\\s*<arguments>(.*?)<\\/arguments>\\s*<\\/tool_call>/gs;
            let match;
            let processedResponse = response;
            
            while ((match = toolCallRegex.exec(response)) !== null) {
                const toolName = match[1].trim();
                const argumentsStr = match[2].trim();
                
                try {
                    const arguments = JSON.parse(argumentsStr);
                    console.log(`🛠️ Executing tool: ${toolName} with args:`, arguments);
                    
                    // Call the MCP tool
                    const toolResult = await callMCPTool(toolName, arguments);
                    
                    // Replace the tool call with the result
                    const toolCallText = match[0];
                    const resultText = `\n\n**Tool Result (${toolName}):**\n${toolResult}\n`;
                    processedResponse = processedResponse.replace(toolCallText, resultText);
                    
                } catch (error) {
                    console.error(`❌ Error executing tool ${toolName}:`, error);
                    const toolCallText = match[0];
                    const errorText = `\n\n**Tool Error (${toolName}):** ${error.message}\n`;
                    processedResponse = processedResponse.replace(toolCallText, errorText);
                }
            }
            
            return processedResponse;
        }
        
        async function callMCPTool(toolName, arguments) {
            try {
                // Create unique request ID
                const requestId = 'tool_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9);
                
                // Send tool call through Swift MCP bridge
                const toolCallMessage = {
                    requestId: requestId,
                    toolName: toolName,
                    arguments: arguments
                };
                
                // This will call the Swift handleCallMCPTool method
                window.webkit.messageHandlers.callMCPTool.postMessage(toolCallMessage);
                
                // Return a promise that resolves when handleMCPToolResponse is called
                return new Promise((resolve, reject) => {
                    // Store callback with unique ID
                    if (!window.mcpToolCallbacks) {
                        window.mcpToolCallbacks = {};
                    }
                    window.mcpToolCallbacks[requestId] = { resolve, reject };
                    
                    // Timeout after 30 seconds for tool calls
                    setTimeout(() => {
                        if (window.mcpToolCallbacks[requestId]) {
                            delete window.mcpToolCallbacks[requestId];
                            reject(new Error('MCP tool call timeout'));
                        }
                    }, 30000);
                });
            } catch (error) {
                console.error('Error calling MCP tool:', error);
                throw error;
            }
        }
        
        // Called by Swift when MCP tool response is received
        window.handleMCPToolResponse = function(requestId, result, error) {
            if (window.mcpToolCallbacks && window.mcpToolCallbacks[requestId]) {
                const callback = window.mcpToolCallbacks[requestId];
                delete window.mcpToolCallbacks[requestId];
                
                if (error) {
                    callback.reject(new Error(error));
                } else {
                    callback.resolve(result);
                }
            } else {
                console.log('No callback found for MCP tool request:', requestId);
            }
        };
        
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
            
            // Update UI to show MCP server status (removed user-visible message)
            const connectedServers = servers.filter(s => s.connected);
            if (connectedServers.length > 0) {
                console.log(`🔗 MCP: ${connectedServers.length} server(s) connected (${connectedServers.map(s => s.name).join(', ')})`);
            }
        };
        
        // Called by Swift to update available MCP tools
        window.updateMCPTools = function(tools) {
            console.log('MCP Tools updated:', tools);
            window.mcpTools = tools;
            window.mcpToolsLoaded = true; // Mark as loaded
            
            if (tools.length > 0) {
                console.log(`🛠️ MCP: ${tools.length} tool(s) available from connected servers`);
                console.log('✅ MCP tools now available for system prompt integration');
            } else {
                console.log('ℹ️ No MCP tools available, but loading complete');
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
            
            // Initialize MCP tools loading state
            window.mcpToolsLoaded = false;
            window.mcpTools = [];
            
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
                
                // MCP initialization happens silently in background
            } catch (error) {
                console.log('MCP not available:', error);
                // Mark MCP as loaded even if not available
                window.mcpToolsLoaded = true;
            }
        }
        
        // Function to wait for MCP tools to be loaded
        async function waitForMCPToolsToLoad(maxWaitTime = 5000) {
            const startTime = Date.now();
            
            while (!window.mcpToolsLoaded && (Date.now() - startTime) < maxWaitTime) {
                console.log('⏳ Waiting for MCP tools to load...');
                await new Promise(resolve => setTimeout(resolve, 100)); // Wait 100ms
            }
            
            if (!window.mcpToolsLoaded) {
                console.log('⚠️ MCP tools loading timeout - proceeding without MCP tools');
                window.mcpTools = window.mcpTools || [];
            } else {
                console.log('✅ MCP tools loaded successfully');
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
        print("🚀 initializeMCPClients() called")
        do {
            print("🔧 About to load MCP servers from config...")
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
    
    func callTool(name: String, arguments: [String: Any]) async -> MCPResult? {
        print("🛠️ MCPServiceManager.callTool called: \(name) with args: \(arguments)")
        
        // Find which server has this tool
        for (serverName, client) in mcpClients {
            if connectionStatus[serverName] == true {
                do {
                    let tools = try await client.listTools()
                    if tools.contains(where: { $0.name == name }) {
                        print("✅ Found tool '\(name)' on server '\(serverName)', calling...")
                        let result = try await client.callTool(name: name, arguments: arguments)
                        print("✅ Tool call successful on server '\(serverName)'")
                        return result
                    }
                } catch {
                    print("❌ Error calling tool '\(name)' on server '\(serverName)': \(error)")
                    // Continue to try other servers
                }
            }
        }
        
        print("❌ Tool '\(name)' not found on any connected MCP server")
        return nil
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
            print("🔧 Using custom config path: \(customPath)")
            return customPath
        }
        
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let standardConfigPath = homeDir.appendingPathComponent(".config/claude/claude_desktop_config.json")
        
        print("🔧 Checking standard config path: \(standardConfigPath.path)")
        // Check if file exists in standard location
        if FileManager.default.fileExists(atPath: standardConfigPath.path) {
            print("✅ Found config at standard location")
            return standardConfigPath.path
        }
        
        // Use absolute path to project directory as fallback
        let projectConfigPath = "/Users/aaron/Projects/HTML-Client/claude_desktop_config.json"
        print("🔧 Checking project config path: \(projectConfigPath)")
        if FileManager.default.fileExists(atPath: projectConfigPath) {
            print("✅ Found config at project location")
            return projectConfigPath
        }
        
        // Final fallback to current directory
        let currentDir = FileManager.default.currentDirectoryPath
        let currentDirConfig = URL(fileURLWithPath: currentDir)
            .appendingPathComponent("claude_desktop_config.json")
        print("🔧 Current directory: \(currentDir)")
        print("🔧 Final fallback config path: \(currentDirConfig.path)")
        return currentDirConfig.path
    }
    
    func setConfigPath(_ path: String) {
        configPath = path
    }
    
    func loadMCPServers() throws -> [MCPServerConfig] {
        let configPath = getCurrentConfigPath()
        let configURL = URL(fileURLWithPath: configPath)
        
        print("🔧 Loading MCP servers from: \(configPath)")
        
        guard FileManager.default.fileExists(atPath: configPath) else {
            print("❌ Config file not found at: \(configPath)")
            throw MCPError(code: -1, message: "Config file not found at: \(configPath)")
        }
        
        print("✅ Config file exists, reading...")
        let configData = try Data(contentsOf: configURL)
        let jsonObject = try JSONSerialization.jsonObject(with: configData, options: [])
        
        guard let configDict = jsonObject as? [String: Any],
              let mcpServersDict = configDict["mcpServers"] as? [String: Any] else {
            print("❌ Invalid config format - missing mcpServers")
            throw MCPError(code: -2, message: "Invalid config format - missing mcpServers")
        }
        
        print("✅ Found mcpServers section with \(mcpServersDict.count) entries")
        var servers: [MCPServerConfig] = []
        
        for (serverName, serverData) in mcpServersDict {
            guard let serverDict = serverData as? [String: Any] else {
                print("⚠️ Skipping invalid server data for: \(serverName)")
                continue
            }
            
            let command = serverDict["command"] as? String ?? ""
            let args = serverDict["args"] as? [String] ?? []
            let enabled = serverDict["enabled"] as? Bool ?? true
            
            print("🔧 Loading server: \(serverName), command: \(command), enabled: \(enabled)")
            
            let server = MCPServerConfig(
                name: serverName,
                command: command,
                args: args,
                enabled: enabled
            )
            servers.append(server)
        }
        
        print("✅ Loaded \(servers.count) MCP server configurations")
        return servers
    }
}

// MARK: - MCP (Model Context Protocol) Implementation

// MARK: - MCP Data Models

// Simplified MCP Message structure for easier JSON handling
struct MCPMessage: Codable {
    let jsonrpc: String = "2.0"
    let id: String?
    let method: String?
    let params: MCPParams?
    let result: MCPResult?
    let error: MCPError?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, method, params, result, error
    }

    init(id: String? = nil, method: String, params: MCPParams? = nil) {
        self.id = id
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }

    init(id: String, result: MCPResult) {
        self.id = id
        self.method = nil
        self.params = nil
        self.result = result
        self.error = nil
    }

    init(id: String?, error: MCPError) {
        self.id = id
        self.method = nil
        self.params = nil
        self.result = nil
        self.error = error
    }
    
    // For notifications (no id)
    init(method: String, params: MCPParams? = nil) {
        self.id = nil
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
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
    let prompts: MCPCapabilityInfo?
    let resources: MCPCapabilityInfo?
    let tools: MCPCapabilityInfo?
    
    init(prompts: MCPCapabilityInfo? = nil, resources: MCPCapabilityInfo? = nil, tools: MCPCapabilityInfo? = nil) {
        self.prompts = prompts
        self.resources = resources
        self.tools = tools
    }
}

// Flexible capability info that can handle both arrays and objects
struct MCPCapabilityInfo: Codable {
    // This can be empty for basic capabilities
    init() {}
    
    init(from decoder: Decoder) throws {
        // Accept both array and object formats
        let container = try decoder.singleValueContainer()
        if let _ = try? container.decode([String].self) {
            // Array format - ignore for now
        } else {
            // Try to decode as a generic dictionary structure
            // Since we can't decode [String: Any] directly, we'll just ignore the content
            // and let the decoder handle whatever structure is there
            _ = try? container.decode([String: String].self)
        }
        // We don't need to store the actual values, just parse successfully
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([String: String]()) // Empty object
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
    let inputSchema: AnyCodable?
    
    enum CodingKeys: String, CodingKey {
        case name, description, inputSchema
    }
}

// Helper struct to handle any JSON structure
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let intValue = try? container.decode(Int.self) {
            value = intValue
        } else if let doubleValue = try? container.decode(Double.self) {
            value = doubleValue
        } else if let stringValue = try? container.decode(String.self) {
            value = stringValue
        } else if let boolValue = try? container.decode(Bool.self) {
            value = boolValue
        } else if let arrayValue = try? container.decode([AnyCodable].self) {
            value = arrayValue.map { $0.value }
        } else if let dictValue = try? container.decode([String: AnyCodable].self) {
            value = dictValue.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let intValue as Int:
            try container.encode(intValue)
        case let doubleValue as Double:
            try container.encode(doubleValue)
        case let stringValue as String:
            try container.encode(stringValue)
        case let boolValue as Bool:
            try container.encode(boolValue)
        case let arrayValue as [Any]:
            let codableArray = arrayValue.map { AnyCodable($0) }
            try container.encode(codableArray)
        case let dictValue as [String: Any]:
            let codableDict = dictValue.mapValues { AnyCodable($0) }
            try container.encode(codableDict)
        default:
            try container.encodeNil()
        }
    }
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
    private let debugMode = true
    private var logFileHandle: FileHandle?
    private var messageBuffer = Data() // Buffer for incomplete messages
    
    @Published var connectionStatus: String = "Disconnected"
    @Published var lastError: String?
    
    init(serverConfig: MCPServerConfig) {
        self.serverConfig = serverConfig
    }
    private func debugLog(_ message: String) {
        if debugMode {
            let timestamp = DateFormatter().string(from: Date())
            print("🔍 [\(timestamp)] MCP[\(serverConfig.name)]: \(message)")
        }
    }
    
    private func traceMessage(_ message: MCPMessage, direction: String) {
        if debugMode {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            if let data = try? encoder.encode(message),
               let json = String(data: data, encoding: .utf8) {
                print("📡 \(direction) [\(serverConfig.name)]:")
                print(json)
                print("📏 Message length: \(data.count) bytes")
            }
        }
    }
    
    deinit {
        // Cancel monitoring task and terminate process
        processMonitorTask?.cancel()
        process?.terminate()
    }
    
    func connect() async throws {
        guard !isConnected else { return }
        
        debugLog("🚀 Starting connection process...")
        
        await MainActor.run {
            connectionStatus = "Connecting..."
        }
        
        // Setup process for MCP server
        process = Process()
        process?.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        
        var arguments = [serverConfig.command]
        arguments.append(contentsOf: serverConfig.args)
        process?.arguments = arguments
        
        debugLog("🔧 Process command: /usr/bin/env \(arguments.joined(separator: " "))")
        
        // Setup pipes for communication
        inputPipe = Pipe()
        outputPipe = Pipe()
        let errorPipe = Pipe()
        
        process?.standardInput = inputPipe
        process?.standardOutput = outputPipe
        process?.standardError = errorPipe
        
        // Start monitoring stderr for errors
        startErrorReading(errorPipe)
        
        do {
            debugLog("🏃 Launching MCP server process...")
            try process?.run()
            
            debugLog("✅ Process launched successfully, PID: \(process?.processIdentifier ?? -1)")
            isConnected = true
            
            await MainActor.run {
                connectionStatus = "Connected"
            }
            
            // Start reading messages
            debugLog("📖 Starting message reading...")
            startReading()
            
            // Start process monitoring
            debugLog("👀 Starting process monitoring...")
            startProcessMonitoring()
            
            // Give process a moment to start up
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            
            // Send initialization with timeout
            debugLog("🤝 Starting MCP handshake...")
            try await withTimeout(seconds: 10) {
                try await self.initialize()
            }
            
            debugLog("✅ MCP connection established successfully!")
            
        } catch {
            debugLog("❌ Connection failed: \(error)")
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
        debugLog("🤝 Step 1: Sending initialize request...")
        
        // Step 1: Send initialize request
        var params = MCPParams()
        params.protocolVersion = "2024-11-05"
        params.capabilities = MCPCapabilities()
        params.clientInfo = MCPClientInfo(name: "OllamaChat", version: "0.8.0")
        
        let initMessage = MCPMessage(
            id: UUID().uuidString,
            method: "initialize",
            params: params
        )
        
        debugLog("📤 Sending initialize message with ID: \(initMessage.id ?? "nil")")
        
        // Send and wait for response
        let initResponse = try await sendMessage(initMessage)
        debugLog("✅ Received initialize response: \(initResponse.result != nil ? "SUCCESS" : "ERROR")")
        
        // Step 2: Send initialized notification (no response expected)
        debugLog("🤝 Step 2: Sending initialized notification...")
        let initializedNotification = MCPMessage(method: "initialized")
        try await sendNotification(initializedNotification)
        debugLog("✅ Initialized notification sent")
        
        // Step 3: Discover available tools and resources
        debugLog("🤝 Step 3: Discovering capabilities...")
        try await discoverCapabilities()
        debugLog("✅ MCP handshake completed successfully!")
    }

    private func sendNotification(_ message: MCPMessage) async throws {
        guard let inputPipe = inputPipe, isConnected else {
            debugLog("❌ Cannot send notification - no input pipe or not connected")
            throw MCPError.serverError
        }
        
        debugLog("📤 Sending notification: \(message.method ?? "unknown")")
        traceMessage(message, direction: "SEND")
        
        let encoder = JSONEncoder()
        let messageData = try encoder.encode(message)
        var dataWithNewline = messageData
        dataWithNewline.append("\n".data(using: .utf8)!)
        
        debugLog("📏 Notification data size: \(dataWithNewline.count) bytes")
        
        inputPipe.fileHandleForWriting.write(dataWithNewline)
        debugLog("✅ Notification sent successfully")
        // Notifications don't expect responses
    }

    private func discoverCapabilities() async throws {
        debugLog("🔍 Discovering tools...")
        
        // List available tools
        let toolsRequest = MCPMessage(
            id: UUID().uuidString,
            method: "tools/list"
        )
        let toolsResponse = try await sendMessage(toolsRequest)
        let toolCount = toolsResponse.result?.tools?.count ?? 0
        debugLog("✅ Found \(toolCount) tools")
        
        debugLog("🔍 Discovering resources...")
        
        // List available resources (optional - not all servers support this)
        do {
            let resourcesRequest = MCPMessage(
                id: UUID().uuidString,
                method: "resources/list"
            )
            let resourcesResponse = try await sendMessage(resourcesRequest)
            let resourceCount = resourcesResponse.result?.resources?.count ?? 0
            debugLog("✅ Found \(resourceCount) resources")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: \(resourceCount)")
        } catch let error as MCPError where error.code == -32601 {
            // Method not found - server doesn't support resources, which is fine
            debugLog("ℹ️ Server doesn't support resources (Method not found) - continuing with tools only")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: 0 (not supported)")
        } catch {
            // Other errors should still be thrown
            debugLog("⚠️ Error discovering resources: \(error) - continuing with tools only")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: 0 (error)")
        }
    }
    
    func sendMessage(_ message: MCPMessage) async throws -> MCPMessage {
        debugLog("📤 Preparing to send message: \(message.method ?? "unknown") with ID: \(message.id ?? "nil")")
        traceMessage(message, direction: "SEND")
        
        guard let inputPipe = inputPipe, isConnected else {
            debugLog("❌ Cannot send message - no input pipe or not connected")
            throw MCPError.serverError
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let encoder = JSONEncoder()
                let messageData = try encoder.encode(message)
                
                // Add newline for JSONRPC over stdio
                var dataWithNewline = messageData
                dataWithNewline.append("\n".data(using: .utf8)!)
                
                debugLog("📏 Message data size: \(dataWithNewline.count) bytes")
                debugLog("📄 Raw JSON: \(String(data: messageData, encoding: .utf8) ?? "invalid")")
                
                if let messageId = message.id {
                    debugLog("⏳ Registering response handler for ID: \(messageId)")
                    pendingRequests[messageId] = { result in
                        switch result {
                        case .success(let response):
                            self.debugLog("✅ Received response for ID: \(messageId)")
                            self.traceMessage(response, direction: "RECV")
                        case .failure(let error):
                            self.debugLog("❌ Error response for ID: \(messageId) - \(error)")
                        }
                        continuation.resume(with: result)
                    }
                }
                
                debugLog("📡 Writing message to input pipe...")
                inputPipe.fileHandleForWriting.write(dataWithNewline)
                debugLog("✅ Message written to pipe successfully")
                
            } catch {
                debugLog("❌ Error preparing message: \(error)")
                continuation.resume(throwing: error)
            }
        }
    }
    
    private func startReading() {
        guard let outputPipe = outputPipe else {
            debugLog("❌ No output pipe available for reading")
            return
        }
        
        debugLog("📖 Setting up message reading handler...")
        let fileHandle = outputPipe.fileHandleForReading
        
        fileHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            
            guard !data.isEmpty else {
                self?.debugLog("📭 Received empty data")
                return
            }
            
            self?.debugLog("📨 Received \(data.count) bytes of data")
            self?.processIncomingData(data)
        }
        
        debugLog("✅ Message reading handler configured")
    }
    
    private func processIncomingData(_ newData: Data) {
        // Append new data to buffer
        messageBuffer.append(newData)
        
        debugLog("📦 Buffer now contains \(messageBuffer.count) bytes")
        
        // Convert buffer to string for processing
        guard let bufferString = String(data: messageBuffer, encoding: .utf8) else {
            debugLog("❌ Failed to convert buffer to UTF-8 string")
            return
        }
        
        debugLog("📄 Buffer content: \(bufferString.prefix(200))...")
        
        // Split by newlines to find complete messages
        let lines = bufferString.components(separatedBy: .newlines)
        
        // Process all complete lines (all but the last, which might be incomplete)
        let completeLines = lines.dropLast()
        let incompleteLastLine = lines.last ?? ""
        
        debugLog("📋 Found \(completeLines.count) complete lines, incomplete: '\(incompleteLastLine.prefix(50))...'")
        
        for (index, line) in completeLines.enumerated() {
            if !line.isEmpty {
                debugLog("📝 Processing complete line \(index + 1): \(line.prefix(100))...")
                processLine(line)
            }
        }
        
        // Keep only the incomplete last line in the buffer
        if incompleteLastLine.isEmpty {
            messageBuffer = Data()
            debugLog("🧹 Buffer cleared - all messages processed")
        } else {
            messageBuffer = incompleteLastLine.data(using: .utf8) ?? Data()
            debugLog("💾 Buffer updated with incomplete line: \(messageBuffer.count) bytes")
        }
    }
    
    private func startErrorReading(_ errorPipe: Pipe) {
        let fileHandle = errorPipe.fileHandleForReading
        
        fileHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            
            let errorString = String(data: data, encoding: .utf8) ?? ""
            self?.debugLog("🚨 STDERR: \(errorString)")
        }
    }

    private func processLine(_ line: String) {
        debugLog("📨 Processing received line: \(line.prefix(200))...")
        guard let data = line.data(using: .utf8) else {
            debugLog("❌ Failed to convert line to UTF-8 data")
            return
        }
        
        do {
            let message = try JSONDecoder().decode(MCPMessage.self, from: data)
            debugLog("✅ Successfully parsed MCP message")
            
            if let id = message.id {
                debugLog("📬 Received response message with ID: \(id)")
                handleResponse(message)
            } else {
                debugLog("📢 Received notification message: \(message.method ?? "unknown")")
                handleNotification(message)
            }
        } catch {
            debugLog("❌ Failed to parse MCP message: \(error)")
            debugLog("📄 Raw line: \(line)")
            debugLog("📊 Line length: \(line.count) characters")
            
            // Try to extract ID from raw JSON to resume any pending continuation
            if let data = line.data(using: .utf8),
               let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let id = jsonObject["id"] as? String {
                debugLog("🔧 Attempting to resume continuation for ID: \(id) with parse error")
                
                if let completion = pendingRequests.removeValue(forKey: id) {
                    let parseError = MCPError(code: -32700, message: "JSON parse error: \(error.localizedDescription)")
                    completion(.failure(parseError))
                    debugLog("✅ Resumed continuation with parse error")
                }
            }
            
            // Try to identify what kind of data we received
            if line.contains("{") && line.contains("}") {
                debugLog("🔍 Line appears to be JSON, checking for common issues...")
                if !line.contains("\"jsonrpc\"") {
                    debugLog("⚠️ Missing jsonrpc field in response")
                }
                if !line.contains("\"2.0\"") {
                    debugLog("⚠️ Missing or incorrect jsonrpc version")
                }
            } else {
                debugLog("⚠️ Line doesn't appear to be JSON format")
            }
        }
    }

    private func handleResponse(_ message: MCPMessage) {
        guard let id = message.id else { return }
        
        debugLog("📬 Handling response for ID: \(id)")
        
        if let completion = pendingRequests.removeValue(forKey: id) {
            if let error = message.error {
                debugLog("❌ Response contains error: \(error)")
                completion(.failure(error))
            } else {
                debugLog("✅ Response successful, resuming continuation")
                completion(.success(message))
            }
        } else {
            debugLog("⚠️ No pending request found for ID: \(id)")
        }
    }

    private func handleNotification(_ message: MCPMessage) {
        // Handle server notifications (progress updates, etc.)
        if let method = message.method {
            print("📢 Received notification: \(method)")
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
