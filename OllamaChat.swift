// OllamaChat.swift - Main application file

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
        
        settingsWindowController?.showWindow(nil as Any?)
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

// MARK: - App Entry Point

@main
struct OllamaChatApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
