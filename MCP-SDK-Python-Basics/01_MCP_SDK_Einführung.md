# 1. MCP SDK für Python - Einführung

## Was ist das Model Context Protocol (MCP)?

Das Model Context Protocol (MCP) ist ein offener Standard, der von Anthropic entwickelt wurde, um eine sichere und standardisierte Verbindung zwischen KI-Modellen (LLMs) und externen Datenquellen oder Tools herzustellen. MCP kann als "USB-C für KI" betrachtet werden - es bietet eine einheitliche Schnittstelle für die Interaktion von KI-Anwendungen mit verschiedenen Systemen.

## Grundkonzept

Mit MCP können Sie:
- Daten über **Resources** an LLMs bereitstellen (ähnlich wie GET-Endpunkte in einer REST-API)
- Funktionalität durch **Tools** bereitstellen (ähnlich wie POST-Endpunkte, mit denen LLMs Aktionen ausführen können)
- Interaktionsmuster durch **Prompts** definieren (wiederverwendbare Vorlagen für LLM-Interaktionen)
- Visuelle Inhalte durch **Images** integrieren

## Das Python-SDK

Das Python-SDK für MCP implementiert die gesamte MCP-Spezifikation und ermöglicht es Ihnen:

- MCP-Clients zu erstellen, die sich mit jedem MCP-Server verbinden können
- MCP-Server zu erstellen, die Ressourcen, Prompts und Tools bereitstellen
- Standard-Transportprotokolle wie stdio und SSE zu verwenden
- Alle MCP-Protokollnachrichten und Lebenszyklus-Events zu verarbeiten

## Installation

Die empfohlene Methode zur Installation des MCP-SDK ist die Verwendung von `uv`:

```bash
# Neues Projekt erstellen
uv init mcp-projektname
cd mcp-projektname

# MCP zum Projekt hinzufügen
uv add "mcp[cli]"
```

Alternativ können Sie auch pip verwenden:

```bash
pip install "mcp[cli]"
```

## Hauptkomponenten des MCP-SDK

### FastMCP-Server

Die `FastMCP`-Klasse ist die Kernschnittstelle zum MCP-Protokoll. Sie bietet eine hochwertige API, die die Erstellung von MCP-Servern vereinfacht:

```python
from mcp.server.fastmcp import FastMCP

# Einfachen MCP-Server erstellen
mcp = FastMCP("Mein Server")

# Mit Abhängigkeiten für Deployment und Entwicklung
mcp = FastMCP("Mein Server", dependencies=["pandas", "numpy"])
```

### Resources

Resources sind Datenquellen, die LLMs lesen können. Sie werden durch Decorator-Funktionen definiert:

```python
@mcp.resource("config://app")
def get_config() -> str:
    """Statische Konfigurationsdaten"""
    return "App-Konfiguration hier"

@mcp.resource("users://{user_id}/profile")
def get_user_profile(user_id: str) -> str:
    """Dynamische Benutzerdaten"""
    return f"Profildaten für Benutzer {user_id}"
```

### Tools

Tools ermöglichen es LLMs, Aktionen auszuführen. Anders als Resources können Tools Berechnungen durchführen und Seiteneffekte haben:

```python
@mcp.tool()
def calculate_bmi(weight_kg: float, height_m: float) -> float:
    """BMI berechnen aus Gewicht in kg und Größe in Metern"""
    return weight_kg / (height_m**2)

@mcp.tool()
async def fetch_weather(city: str) -> str:
    """Aktuelles Wetter für eine Stadt abrufen"""
    # Implementierung hier...
    return f"Wetter in {city}: sonnig, 22°C"
```

### Prompts

Prompts sind wiederverwendbare Vorlagen für LLM-Interaktionen:

```python
@mcp.prompt()
def review_code(code: str) -> str:
    return f"Bitte überprüfe diesen Code:\n\n{code}"
```

### Context

Das Context-Objekt gibt Tools und Resources Zugriff auf MCP-Funktionen:

```python
@mcp.tool()
async def long_task(files: list[str], ctx: Context) -> str:
    """Mehrere Dateien mit Fortschrittsverfolgung verarbeiten"""
    for i, file in enumerate(files):
        ctx.info(f"Verarbeite {file}")
        await ctx.report_progress(i, len(files))
    return "Verarbeitung abgeschlossen"
```

## Server-Ausführung

Es gibt verschiedene Möglichkeiten, einen MCP-Server auszuführen:

### Entwicklungsmodus mit MCP Inspector

```bash
mcp dev server.py
```

### Claude Desktop Integration

```bash
mcp install server.py

# Mit benutzerdefiniertem Namen
mcp install server.py --name "Mein Analytics-Server"

# Mit Umgebungsvariablen
mcp install server.py -v API_KEY=abc123 -v DB_URL=postgres://...
```

### Direkte Ausführung

```python
if __name__ == "__main__":
    mcp.run()
```

Im nächsten Kapitel werden wir uns detaillierter mit der Erstellung eines einfachen MCP-Servers beschäftigen.