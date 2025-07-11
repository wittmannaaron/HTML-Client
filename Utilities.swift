// Utilities.swift - Utility functions

import Cocoa

// MARK: - Utility Functions

extension NSApplication {
    
    // MARK: - Custom App Icon Creation
    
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
}

// MARK: - HTML Content Generator

class HTMLContentGenerator {
    
    static func generateChatHTML() -> String {
        return """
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
                    appendMessage('System', `🤖 Auto-selected LLM: ${defaultModel}`);
                    console.log(`🤖 Auto-selected default LLM: ${defaultModel}`);
                } else if (models.length > 0) {
                    // Fallback to first available model
                    llmSelect.value = models[0].name;
                    appendMessage('System', `🤖 Auto-selected LLM: ${models[0].name} (first available)`);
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
                
                // Show MCP status immediately
                appendMessage('System', '🔧 Initialisiere MCP (Model Context Protocol) Server...');
            } catch (error) {
                console.log('MCP not available:', error);
                appendMessage('System', '⚠️ MCP nicht verfügbar - verwende Standard-Modus');
                // Mark MCP as loaded even if not available
                window.mcpToolsLoaded = true;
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
    }
}

// MARK: - Menu Setup Utilities

class MenuSetupUtilities {
    
    static func setupMainMenu() -> NSMenu {
        let mainMenu = NSMenu()
        
        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        
        let appName = Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "OllamaChat"
        
        appMenu.addItem(withTitle: "About \(appName)", action: #selector(AppDelegate.showAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Settings...", action: #selector(AppDelegate.showSettings), keyEquivalent: ",")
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
        
        fileMenu.addItem(withTitle: "New Chat", action: #selector(AppDelegate.newChat), keyEquivalent: "n")
        fileMenu.addItem(NSMenuItem.separator())
        fileMenu.addItem(withTitle: "Save Chat", action: #selector(AppDelegate.saveChat), keyEquivalent: "s")
        fileMenu.addItem(withTitle: "Export Chat", action: #selector(AppDelegate.exportChat), keyEquivalent: "e")
        fileMenu.addItem(NSMenuItem.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)
        
        // Edit Menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        
        editMenu.addItem(withTitle: "Undo", action: #selector(AppDelegate.undoInput), keyEquivalent: "z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Copy", action: #selector(AppDelegate.copyText), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(AppDelegate.pasteText), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(AppDelegate.selectAll), keyEquivalent: "a")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Clear Chat", action: #selector(AppDelegate.clearChat), keyEquivalent: "k")
        
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        
        // View Menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        
        viewMenu.addItem(withTitle: "Zoom In", action: #selector(AppDelegate.zoomIn), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out", action: #selector(AppDelegate.zoomOut), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Reset Zoom", action: #selector(AppDelegate.resetZoom), keyEquivalent: "0")
        viewMenu.addItem(NSMenuItem.separator())
        viewMenu.addItem(withTitle: "Toggle Developer Tools", action: #selector(AppDelegate.toggleDeveloperTools), keyEquivalent: "i")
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
        
        return mainMenu
    }
}

// MARK: - JavaScript Bridge Utilities

class JavaScriptBridgeUtilities {
    
    static func createCORSScript() -> String {
        return """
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
    }
}