# 6.1 MCP-Integration mit Anthropic SDK

In diesem Unterkapitel werden wir uns mit der Integration des MCP-SDK mit dem Anthropic SDK beschäftigen. Anthropic's Claude bietet eine sehr gute native Unterstützung für MCP.

## Einführung

Anthropic hat das Model Context Protocol (MCP) entwickelt und unterstützt es daher auf vorbildliche Weise. Die Integration zwischen dem MCP-SDK und dem Anthropic SDK ermöglicht es, auf einfache Weise Verbindungen zwischen Claude und externen Tools herzustellen.

## Implementierung eines Anthropic MCP-Clients

Hier ist ein vollständiges Beispiel für einen Client, der Claude mit MCP-Servern verbindet:

```python
# anthropic_mcp_integration.py
import os
import asyncio
import json
from typing import List, Dict, Any
from contextlib import AsyncExitStack
from dotenv import load_dotenv
from anthropic import AsyncAnthropic
from mcp import ClientSession, StdioServerParameters, Tool
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

class AnthropicMCPClient:
    def __init__(self):
        self.exit_stack = AsyncExitStack()
        self.anthropic = AsyncAnthropic(api_key=os.environ.get("ANTHROPIC_API_KEY"))
        self.session = None
        self.tools = []
        self.messages = []  # Gesprächsverlauf

    async def connect_to_server(self, script_path):
        # Dateiendung überprüfen
        if script_path.endswith(".py"):
            command = "python"
        elif script_path.endswith(".js"):
            command = "node"
        else:
            raise ValueError("Nicht unterstützter Skripttyp. Nur .py und .js werden unterstützt.")

        # Server-Parameter erstellen
        server_params = StdioServerParameters(
            command=command,
            args=[script_path],
        )

        # Mit dem Server verbinden
        read, write = await self.exit_stack.enter_async_context(stdio_client(server_params))
        self.session = await self.exit_stack.enter_async_context(ClientSession(read, write))
        
        # Verbindung initialisieren
        await self.session.initialize()
        
        # Verfügbare Tools auflisten
        tools_result = await self.session.list_tools()
        self.tools = tools_result.tools
        
        # Verfügbare Resources auflisten
        resources_result = await self.session.list_resources()
        self.resources = resources_result.resources
        
        print(f"Verbunden mit Server: {len(self.tools)} Tools und {len(self.resources)} Resources verfügbar")

    async def process_query(self, query: str) -> str:
        # Anfrage zum Gesprächsverlauf hinzufügen
        self.messages.append({"role": "user", "content": query})
        
        # Lade verfügbare Ressourcen, die für den Kontext nützlich sein könnten
        resource_contents = []
        for resource in self.resources:
            if "status" in resource.name or "system" in resource.name:
                try:
                    content, mime_type = await self.session.read_resource(resource.name)
                    resource_contents.append(f"Resource {resource.name}:\n{content}")
                except Exception as e:
                    print(f"Fehler beim Lesen der Resource {resource.name}: {str(e)}")
        
        # Resource-Inhalte zur Anfrage hinzufügen, wenn vorhanden
        if resource_contents:
            resource_message = "Verfügbare Systemressourcen:\n\n" + "\n\n".join(resource_contents)
            self.messages.append({"role": "user", "content": resource_message})
        
        # Anfrage an Claude senden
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
        
        # Antwort zum Gesprächsverlauf hinzufügen
        assistant_message = {"role": "assistant", "content": response.content[0].text}
        self.messages.append(assistant_message)
        
        # Tool-Aufrufe verarbeiten
        if response.tool_use:
            for tool_use in response.tool_use:
                print(f"\nTool verwendet: {tool_use.name}")
                print(f"Tool-Parameter: {json.dumps(tool_use.input, indent=2)}")
                
                try:
                    # Tool-Aufruf
                    tool_result = await self.session.call_tool(
                        tool_use.name, 
                        tool_use.input
                    )
                    
                    # Tool-Ergebnis verarbeiten
                    result_message = f"Ergebnis des Tool-Aufrufs {tool_use.name}:\n{tool_result}"
                    print(f"\n{result_message}")
                    
                    # Ergebnis zum Gesprächsverlauf hinzufügen
                    self.messages.append({"role": "user", "content": result_message})
                    
                    # Weitere Antwort von Claude anfordern
                    follow_up = await self.anthropic.messages.create(
                        model="claude-3-opus-20240229",
                        max_tokens=1500,
                        messages=self.messages
                    )
                    
                    # Antwort zum Gesprächsverlauf hinzufügen
                    assistant_message = {"role": "assistant", "content": follow_up.content[0].text}
                    self.messages.append(assistant_message)
                    
                    # Antwort aktualisieren
                    assistant_message["content"] = follow_up.content[0].text
                    
                except Exception as e:
                    error_message = f"Fehler bei Tool-Aufruf: {str(e)}"
                    print(f"\n{error_message}")
                    self.messages.append({"role": "user", "content": error_message})
        
        return assistant_message["content"]

    async def interactive_chat(self):
        print("=== Interaktiver Anthropic MCP-Chat ===")
        print("Geben Sie 'exit' ein, um den Chat zu beenden.")
        
        while True:
            try:
                # Benutzereingabe
                query = input("\nSie: ")
                if query.lower() in ["exit", "quit", "ende"]:
                    break
                
                print("\nVerarbeite Anfrage...")
                response = await self.process_query(query)
                
                print("\nClaude:")
                print(response)
                
            except KeyboardInterrupt:
                print("\nBeende Chat...")
                break
            except Exception as e:
                print(f"\nFehler: {str(e)}")

    async def cleanup(self):
        await self.exit_stack.aclose()
        print("Verbindungen geschlossen.")

async def main():
    client = AnthropicMCPClient()
    
    try:
        # Skriptpfad vom Benutzer abfragen
        script_path = input("Pfad zum MCP-Server-Skript: ")
        
        # Mit dem Server verbinden
        await client.connect_to_server(script_path)
        
        # Interaktiven Chat starten
        await client.interactive_chat()
    finally:
        # Ressourcen freigeben
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(main())
```

## Schlüsselkomponenten der Anthropic-Integration

### 1. Vorbereitung der Tools

Claude benötigt die MCP-Tools in einem bestimmten Format. Die Tools werden wie folgt vorbereitet:

```python
tools=[{
    "name": tool.name,
    "description": tool.description,
    "input_schema": tool.inputSchema
} for tool in self.tools]
```

### 2. Tool-Antworten verarbeiten

Wenn Claude ein Tool verwendet, werden die Tool-Ergebnisse zurück an Claude gesendet, um eine endgültige Antwort zu erhalten:

```python
# Tool-Ergebnis zum Gesprächsverlauf hinzufügen
self.messages.append({"role": "user", "content": result_message})

# Weitere Antwort von Claude anfordern
follow_up = await self.anthropic.messages.create(
    model="claude-3-opus-20240229",
    max_tokens=1500,
    messages=self.messages
)
```

### 3. Nutzung von Resources

Der MCP-Client kann auch Resources vom Server abrufen und sie zum Kontext hinzufügen:

```python
for resource in self.resources:
    if "status" in resource.name or "system" in resource.name:
        content, mime_type = await self.session.read_resource(resource.name)
        resource_contents.append(f"Resource {resource.name}:\n{content}")
```

## Vorteile der Anthropic-Integration

1. **Native Unterstützung**: Da MCP von Anthropic entwickelt wurde, ist die Integration nahtlos und gut dokumentiert.
2. **Optimierte Toolnutzung**: Claude ist speziell für die Nutzung von MCP-Tools trainiert.
3. **Gesprächsverlauf-Management**: Der Client verwaltet den Gesprächsverlauf automatisch, einschließlich Tool-Aufrufen und -Ergebnissen.
4. **Resource-Integration**: Der Client kann automatisch relevante Resources aus dem MCP-Server in den Kontext einbinden.

## Anwendungsbeispiel: Integration mit dem SQLite-Server

Hier ist ein konkretes Beispiel, wie Sie den Anthropic MCP-Client mit dem SQLite-Server verwenden können:

```python
# Beispielskript zum Ausführen des Clients mit dem SQLite-Server
import asyncio
from anthropic_mcp_integration import AnthropicMCPClient

async def run_with_sqlite():
    client = AnthropicMCPClient()
    
    try:
        # Mit dem SQLite-Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py"
        await client.connect_to_server(script_path)
        
        # Beispielanfrage für Datenanalyse
        response = await client.process_query(
            "Erstelle eine Beispieltabelle mit Verkaufsdaten und analysiere dann die monatlichen Trends."
        )
        
        print("\nAntwort von Claude:")
        print(response)
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_with_sqlite())
```

Im nächsten Unterkapitel werden wir die Integration des MCP-SDK mit dem OpenAI SDK betrachten.