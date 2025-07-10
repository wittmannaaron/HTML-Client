# 7.1 Datenbankgestützte Geschäftsanalyse mit SQLite-Server

In diesem Unterkapitel erstellen wir eine Anwendung, die den SQLite-Server nutzt, um Geschäftsdaten zu analysieren.

## Übersicht

Die Anwendung führt folgende Operationen durch:
1. Verbindung zum SQLite-Server herstellen
2. Eine Beispieldatenbank mit Tabellen für Verkäufe, Produkte und Kunden erstellen
3. Datenanalyse mit Hilfe von Claude durchführen
4. Erkenntnisse in einem Business-Insights-Memo sammeln

## Implementierung

```python
# business_analysis.py
import os
import asyncio
from dotenv import load_dotenv
from anthropic import AsyncAnthropic
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

class BusinessAnalysisApp:
    def __init__(self):
        self.anthropic = AsyncAnthropic(api_key=os.environ.get("ANTHROPIC_API_KEY"))
        self.session = None
        self.messages = []
    
    async def connect_to_sqlite_server(self, script_path):
        print("Verbinde mit SQLite-Server...")
        server_params = StdioServerParameters(
            command="python",
            args=[script_path],
        )
        
        # Mit dem Server verbinden
        read, write = await stdio_client(server_params)
        self.session = ClientSession(read, write)
        
        # Verbindung initialisieren
        await self.session.initialize()
        
        # Verfügbare Tools auflisten
        tools_result = await self.session.list_tools()
        self.tools = tools_result.tools
        
        print(f"Verbunden mit SQLite-Server: {len(self.tools)} Tools verfügbar")
    
    async def setup_sample_database(self):
        # Tabellen erstellen
        await self.session.call_tool(
            "create_table",
            {
                "query": """
                CREATE TABLE IF NOT EXISTS sales (
                    id INTEGER PRIMARY KEY,
                    date TEXT,
                    product_id INTEGER,
                    quantity INTEGER,
                    price REAL,
                    customer_id INTEGER
                )
                """
            }
        )
        
        # Weitere Tabellen und Beispieldaten...
        # (Code gekürzt für Übersichtlichkeit)
    
    async def analyze_business_data(self):
        print("\nStarte Geschäftsdatenanalyse...")
        
        # Anfrage an Claude senden
        self.messages.append({
            "role": "user", 
            "content": "Ich möchte unsere Geschäftsdaten analysieren. Welche Produkte verkaufen sich am besten und welche Kundensegmente sind am profitabelsten?"
        })
        
        response = await self.anthropic.messages.create(
            model="claude-3-opus-20240229",
            max_tokens=1500,
            messages=self.messages,
            tools=[{
                "name": tool.name,
                "description": tool.description,
                "input_schema": tool.inputSchema
            } for tool in self.tools]
        )
        
        # Tool-Aufrufe verarbeiten
        # (Code gekürzt für Übersichtlichkeit)
        
        # Insights-Memo abrufen
        insights_memo, _ = await self.session.read_resource("memo://insights")
        print("\nBusiness Insights Memo:\n" + insights_memo)
    
    async def close(self):
        if self.session:
            await self.session.close()

async def main():
    app = BusinessAnalysisApp()
    
    try:
        await app.connect_to_sqlite_server("/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py")
        await app.setup_sample_database()
        await app.analyze_business_data()
    finally:
        await app.close()

if __name__ == "__main__":
    asyncio.run(main())
```

## Beispielinteraktion

Der LLM-Agent kann folgende Arten von Analysen durchführen:

1. **Produktanalyse**: Identifizieren der meistverkauften und profitabelsten Produkte
2. **Kundensegmentierung**: Analyse von Kundendaten nach Segment und Region
3. **Zeitreihenanalyse**: Erkennen von Trends über verschiedene Zeiträume
4. **Automatische Erkenntnisgewinnung**: Sammeln wichtiger Erkenntnisse im Business-Insights-Memo

## Vorteile

Die Integration des SQLite-Servers mit einem LLM bietet folgende Vorteile:

- **Natürlichsprachliche Datenanalyse**: Komplexe SQL-Anfragen werden vom LLM erstellt
- **Automatisierte Erkenntnisgewinnung**: LLM extrahiert wichtige Geschäftserkenntnisse
- **Einfacher Einstieg**: Kein fortgeschrittenes SQL-Wissen erforderlich
- **Wiederverwendbare Komponenten**: Der SQL-Server kann mit verschiedenen LLMs verwendet werden