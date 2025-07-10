# 2. Einfacher MCP-Server erstellen

In diesem Kapitel lernen Sie, wie Sie einen einfachen MCP-Server mit dem Python-SDK erstellen können. Wir werden einen grundlegenden Server entwickeln, der einige Ressourcen und Tools bereitstellt.

## Grundstruktur eines MCP-Servers

Ein einfacher MCP-Server besteht aus:
1. Import der FastMCP-Klasse
2. Erstellung einer Server-Instanz
3. Definition von Ressourcen, Tools und Prompts
4. Ausführung des Servers

## Ein einfacher Echo-Server

Beginnen wir mit einem einfachen Echo-Server, der sowohl Resources als auch Tools bietet:

```python
# echo_server.py
from mcp.server.fastmcp import FastMCP

# MCP-Server erstellen
mcp = FastMCP("Echo")

# Eine Resource definieren
@mcp.resource("echo://{message}")
def echo_resource(message: str) -> str:
    """Eine Nachricht als Resource wiedergeben"""
    return f"Resource Echo: {message}"

# Ein Tool definieren
@mcp.tool()
def echo_tool(message: str) -> str:
    """Eine Nachricht als Tool wiedergeben"""
    return f"Tool Echo: {message}"

# Ein Prompt definieren
@mcp.prompt()
def echo_prompt(message: str) -> str:
    """Ein Echo-Prompt erstellen"""
    return f"Bitte verarbeite diese Nachricht: {message}"

# Server ausführen
if __name__ == "__main__":
    mcp.run()
```

## Ein Rechner-Server

Jetzt erstellen wir einen Server mit mathematischen Funktionen:

```python
# calculator_server.py
from mcp.server.fastmcp import FastMCP

# MCP-Server erstellen
mcp = FastMCP("Rechner")

# Tools für mathematische Operationen
@mcp.tool()
def add(a: float, b: float) -> float:
    """Zwei Zahlen addieren"""
    return a + b

@mcp.tool()
def subtract(a: float, b: float) -> float:
    """Erste Zahl minus zweite Zahl"""
    return a - b

@mcp.tool()
def multiply(a: float, b: float) -> float:
    """Zwei Zahlen multiplizieren"""
    return a * b

@mcp.tool()
def divide(a: float, b: float) -> float:
    """Erste Zahl geteilt durch zweite Zahl"""
    if b == 0:
        raise ValueError("Division durch Null ist nicht erlaubt")
    return a / b

# Eine Resource für Beispielberechnungen
@mcp.resource("examples://calculations")
def get_calculation_examples() -> str:
    """Beispiele für die Verwendung des Rechners"""
    return """
    Beispiele für Rechner-Befehle:
    - "Addiere 5 und 3"
    - "Was ist 10 minus 7?"
    - "Multipliziere 4 mit 6"
    - "Teile 20 durch 5"
    """

# Server ausführen
if __name__ == "__main__":
    mcp.run()
```

## Ein Wetter-Server

Als komplexeres Beispiel erstellen wir einen Wetter-Server, der mit einer externen API interagiert:

```python
# weather_server.py
import httpx
from mcp.server.fastmcp import FastMCP, Context

# MCP-Server erstellen
mcp = FastMCP("Wetter")

# Hilfsfunktion für den API-Aufruf
async def get_weather_data(city: str) -> dict:
    """Wetterdaten für eine Stadt von einer öffentlichen API abrufen"""
    async with httpx.AsyncClient() as client:
        response = await client.get(
            f"https://api.openweathermap.org/data/2.5/weather",
            params={
                "q": city,
                "appid": "YOUR_API_KEY", # Ersetzen Sie dies durch Ihren API-Schlüssel
                "units": "metric"
            }
        )
        return response.json()

# Wetter-Tool definieren
@mcp.tool()
async def get_current_weather(city: str, ctx: Context) -> str:
    """Aktuelles Wetter für eine Stadt abrufen"""
    try:
        ctx.info(f"Rufe Wetterdaten für {city} ab...")
        weather_data = await get_weather_data(city)
        
        if "main" not in weather_data:
            return f"Konnte keine Wetterdaten für {city} finden."
            
        temp = weather_data["main"]["temp"]
        humidity = weather_data["main"]["humidity"]
        description = weather_data["weather"][0]["description"]
        
        return f"""
        Aktuelles Wetter in {city}:
        - Temperatur: {temp}°C
        - Luftfeuchtigkeit: {humidity}%
        - Bedingungen: {description}
        """
    except Exception as e:
        return f"Fehler beim Abrufen des Wetters: {str(e)}"

# Eine Resource für beliebte Städte
@mcp.resource("weather://popular-cities")
def get_popular_cities() -> str:
    """Liste beliebter Städte für Wetterabfragen"""
    return """
    Beliebte Städte für Wetterabfragen:
    - Berlin
    - New York
    - Tokyo
    - London
    - Paris
    - Sydney
    """

# Server ausführen
if __name__ == "__main__":
    mcp.run()
```

## Erweiterte Konzepte: Lifespan-Management

Für fortgeschrittenere Anwendungsfälle können Sie das Lifespan-Management verwenden, um Ressourcen beim Start zu initialisieren und beim Herunterfahren zu bereinigen:

```python
# advanced_server.py
from contextlib import asynccontextmanager
from collections.abc import AsyncIterator
from dataclasses import dataclass

from mcp.server.fastmcp import FastMCP, Context

# Eine Datenbank-Klasse simulieren
class Database:
    @classmethod
    async def connect(cls):
        print("Datenbankverbindung herstellen...")
        return cls()
        
    async def disconnect(self):
        print("Datenbankverbindung schließen...")
        
    def query(self, sql):
        return f"Ergebnis der Abfrage: {sql}"

@dataclass
class AppContext:
    db: Database

# MCP-Server erstellen
mcp = FastMCP("Erweiterter Server")

# Lifespan-Manager definieren
@asynccontextmanager
async def app_lifespan(server: FastMCP) -> AsyncIterator[AppContext]:
    """Anwendungslebenszyklus mit typsicherem Kontext verwalten"""
    # Initialisierung beim Start
    db = await Database.connect()
    try:
        yield AppContext(db=db)
    finally:
        # Bereinigung beim Herunterfahren
        await db.disconnect()

# Lifespan zum Server hinzufügen
mcp = FastMCP("Erweiterter Server", lifespan=app_lifespan)

# Ein Tool, das auf die initialisierte Datenbank zugreift
@mcp.tool()
def query_db(sql: str, ctx: Context) -> str:
    """Eine SQL-Abfrage an die Datenbank senden"""
    db = ctx.request_context.lifespan_context.db
    return db.query(sql)

# Server ausführen
if __name__ == "__main__":
    mcp.run()
```

## Testen Ihres Servers

Sie können Ihren Server im Entwicklungsmodus mit dem MCP Inspector testen:

```bash
mcp dev server.py
```

Oder Sie können ihn in Claude Desktop installieren:

```bash
mcp install server.py
```

Im nächsten Kapitel werden wir uns damit beschäftigen, wie Sie einen MCP-Client erstellen, der mit einem MCP-Server interagiert.