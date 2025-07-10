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
├── build_app.sh          # Build-Script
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
