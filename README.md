# 🦙 OllamaChat - Native macOS Chat Client

Eine native macOS-Anwendung für die Kommunikation mit lokalen Ollama LLM-Instanzen. Die App bietet eine benutzerfreundliche WebKit-basierte Oberfläche für Chat-Gespräche mit verschiedenen Large Language Models.

## ✨ Features

- **Native macOS App** mit WebKit-Engine
- **Direkte Verbindung** zu lokalem Ollama-Service (Port 11434)
- **LLM-Auswahl** aus verfügbaren Ollama-Modellen
- **Einfache Chat-Oberfläche** mit Conversation-Memory
- **Debug-Tools** für Verbindungsprobleme
- **Custom App-Icon** mit Lama-Emoji

## 🚀 Installation & Build

### Voraussetzungen
- macOS 10.15+ (Catalina oder neuer)
- Xcode Command Line Tools
- Swift Compiler
- Laufender Ollama-Service auf Port 11434

### Build-Prozess
```bash
# Projekt klonen/herunterladen
cd OllamaChat

# App kompilieren
./build_app.sh

# App starten
open build/OllamaChat.app
```

## ⚙️ Technische Besonderheiten

### Environment Variables & PATH-Konfiguration

**Problem:** MCP-Server wurden nicht erkannt, wenn die App per Finder-Doppelklick gestartet wurde (nur Terminal-Launch funktionierte).

**Lösung:** Automatische PATH-Erweiterung in `MCP-connector.swift`:
```swift
// Set environment variables to ensure proper PATH for Finder launch
var environment = ProcessInfo.processInfo.environment
if let existingPath = environment["PATH"] {
    // Add common Node.js paths that might be missing when launched from Finder
    let nodePaths = [
        "/usr/local/bin",
        "/opt/homebrew/bin", 
        "/opt/homebrew/lib/node_modules/.bin",
        "/usr/local/lib/node_modules/.bin",
        NSHomeDirectory() + "/.npm-global/bin"
    ]
    
    let missingPaths = nodePaths.filter { !existingPath.components(separatedBy: ":").contains($0) }
    if !missingPaths.isEmpty {
        environment["PATH"] = (missingPaths + pathComponents).joined(separator: ":")
    }
}
process?.environment = environment
```

**Erkenntnis:** 
- **Terminal-Launch:** Vollständiger PATH mit allen Node.js/npm-Pfaden
- **Finder-Launch:** Eingeschränkter PATH ohne Node.js-Pfade
- **Fix:** Automatische Erkennung und Ergänzung fehlender Pfade

### MCP (Model Context Protocol) Integration

Die App unterstützt MCP-Server für erweiterte Funktionalitäten:

1. **Modular aufgebaut:**
   - `Models.swift` - MCP-Datenstrukturen
   - `MCP-connector.swift` - Client-Implementierung mit PATH-Fix
   - `ViewControllers.swift` - UI für MCP-Konfiguration
   - `Utilities.swift` - Hilfsfunktionen

2. **Konfiguration:**
   - Verwendet `claude_desktop_config.json` Format
   - Automatische Pfad-Erkennung: `~/.config/claude/`, Projektverzeichnis
   - UI für Server-Management in Settings

3. **Tool-Integration:**
   - WebKit-JavaScript Bridge für MCP-Tool-Aufrufe
   - Automatische Tool-Discovery von verbundenen Servern
   - System-Prompt-Integration für LLM-Tool-Nutzung

### CORS-Konfiguration
Die App nutzt eine **mehrschichtige CORS-Lösung** für die Kommunikation mit dem lokalen Ollama-Service:

1. **WebKit-Konfiguration:**
   - Alle Sicherheitsbeschränkungen gelockert
   - `allowFileAccessFromFileURLs` und `allowUniversalAccessFromFileURLs` aktiviert
   - `limitsNavigationsToAppBoundDomains` deaktiviert

2. **JavaScript CORS-Override:**
   ```javascript
   // Fetch-API wird überschrieben für CORS-Kompatibilität
   window.fetch = function(url, options = {}) {
       const newOptions = {
           ...options,
           mode: 'cors',
           credentials: 'omit',
           cache: 'no-cache',
           referrerPolicy: 'no-referrer'
       };
       
       // Fallback auf 'no-cors' bei Fehlern
       return originalFetch(url, newOptions)
           .catch(() => originalFetch(url, {...newOptions, mode: 'no-cors'}));
   };
   ```

3. **Ollama-Service Konfiguration:**
   - Erfordert **persistente CORS-Änderungen** am lokalen Ollama-Service
   - Direkter Zugriff auf Port 11434 ohne zusätzlichen Proxy

### WebKit-Integration
- **WKNavigationDelegate** und **WKUIDelegate** für vollständige JavaScript-Unterstützung
- **User Content Controller** für JavaScript-Injection
- **Custom App Icon** programmatisch generiert

## 🔧 Troubleshooting

### Verbindungsprobleme
1. **Debug-Test-Button** verwenden für detaillierte Diagnose
2. Ollama-Service Status prüfen: `ollama list`
3. Port 11434 Erreichbarkeit testen: `curl http://localhost:11434/api/tags`

### Häufige Probleme
- **Keine Modelle sichtbar:** Ollama-Service nicht gestartet oder keine Modelle installiert
- **CORS-Fehler:** Ollama-Service ohne CORS-Konfiguration
- **App startet nicht:** Swift-Compiler oder macOS-Version zu alt

## 📋 Einschränkungen

### Markdown-Unterstützung
- ✅ **Unterstützt:** Fettschrift, Kursiv, Code-Blöcke
- ❌ **Nicht unterstützt:** Tabellen, komplexe HTML-Strukturen
- ❌ **Keine Tabellen-Darstellung** im Chat

### Funktionsumfang
- **Nur Text-Chat** (keine Datei-Uploads oder Bilder)
- **Lokal begrenzt** auf Ollama-Service
- **Keine Persistence** von Chat-Verläufen zwischen App-Neustarts

## 🛠️ Entwicklung

### Projektstruktur
```
OllamaChat/
├── OllamaChat.swift      # Haupt-App mit WebKit-Integration
├── Models.swift          # MCP-Datenstrukturen
├── MCP-connector.swift   # MCP-Client mit PATH-Fix
├── ViewControllers.swift # UI-Controller (Settings, etc.)
├── Utilities.swift       # Hilfsfunktionen
├── build_app.sh          # Build-Script (kompiliert alle Module)
├── build/                # Generierte App
│   └── OllamaChat.app
└── README.md
```

### CORS-Entwicklung
Die CORS-Konfiguration war ein **langwieriger Entwicklungsprozess**, da WebKit standardmäßig localhost-zu-localhost Verbindungen blockiert. Die aktuelle Lösung kombiniert:
- WebKit-Sicherheitslockerungen
- JavaScript Fetch-API Override
- Modifizierte Ollama-Service-Konfiguration

## 📜 Lizenz

Dieses Projekt ist für den persönlichen und educativen Gebrauch gedacht.

## 🤝 Beitragen

Bei Problemen oder Verbesserungsvorschlägen bitte ein Issue erstellen oder Pull Request einreichen.
