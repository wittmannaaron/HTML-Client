# 6.2 MCP-Integration mit OpenAI SDK

In diesem Unterkapitel werden wir uns mit der Integration des MCP-SDK mit dem OpenAI SDK beschäftigen. Obwohl OpenAI nicht der Entwickler des MCP-Protokolls ist, hat das Unternehmen das Protokoll adaptiert und unterstützt es in seinem SDK.

## Einführung

OpenAI hat 2025 offizielle Unterstützung für das Model Context Protocol hinzugefügt, was es ermöglicht, MCP-Server nahtlos mit OpenAI-Modellen zu verbinden. Dies erfolgt über den Funktionsaufruf-Mechanismus (Function Calling) von OpenAI.

## Implementierung eines OpenAI MCP-Clients

Hier ist ein vollständiges Beispiel für einen Client, der OpenAI-Modelle mit MCP-Servern verbindet:

```python
# openai_mcp_integration.py
import os
import asyncio
import json
from typing import List, Dict, Any
from contextlib import AsyncExitStack
from dotenv import load_dotenv
from openai import AsyncOpenAI
from mcp import ClientSession, StdioServerParameters, Tool
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

class OpenAIMCPClient:
    def __init__(self):
        self.exit_stack = AsyncExitStack()
        self.openai = AsyncOpenAI(api_key=os.environ.get("OPENAI_API_KEY"))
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
        
        # Lade verfügbare Ressourcen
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
            self.messages.append({"role": "system", "content": resource_message})
        
        # OpenAI-Tools vorbereiten
        openai_tools = [
            {
                "type": "function",
                "function": {
                    "name": tool.name,
                    "description": tool.description,
                    "parameters": json.loads(tool.inputSchema)
                }
            }
            for tool in self.tools
        ]
        
        # Anfrage an OpenAI senden
        response = await self.openai.chat.completions.create(
            model="gpt-4o",
            messages=self.messages,
            tools=openai_tools,
            tool_choice="auto"
        )
        
        # Antwort von OpenAI
        message = response.choices[0].message
        
        # Zum Gesprächsverlauf hinzufügen
        self.messages.append({
            "role": "assistant",
            "content": message.content or "",
            "tool_calls": message.tool_calls
        })
        
        # Tool-Aufrufe verarbeiten
        if message.tool_calls:
            for tool_call in message.tool_calls:
                tool_name = tool_call.function.name
                tool_args = json.loads(tool_call.function.arguments)
                
                print(f"\nTool verwendet: {tool_name}")
                print(f"Tool-Parameter: {json.dumps(tool_args, indent=2)}")
                
                try:
                    # Tool-Aufruf
                    tool_result = await self.session.call_tool(tool_name, tool_args)
                    tool_result_str = str(tool_result)
                    
                    print(f"\nTool-Ergebnis: {tool_result_str[:100]}...")
                    
                    # Ergebnis zum Gesprächsverlauf hinzufügen
                    self.messages.append({
                        "role": "tool",
                        "tool_call_id": tool_call.id,
                        "content": tool_result_str
                    })
                except Exception as e:
                    error_message = f"Fehler bei Tool-Aufruf: {str(e)}"
                    self.messages.append({
                        "role": "tool",
                        "tool_call_id": tool_call.id,
                        "content": error_message
                    })
            
            # Weitere Antwort von OpenAI anfordern
            response = await self.openai.chat.completions.create(
                model="gpt-4o",
                messages=self.messages
            )
            
            message = response.choices[0].message
            
            # Antwort zum Gesprächsverlauf hinzufügen
            self.messages.append({
                "role": "assistant",
                "content": message.content
            })
        
        return message.content

    async def interactive_chat(self):
        print("=== Interaktiver OpenAI MCP-Chat ===")
        print("Geben Sie 'exit' ein, um den Chat zu beenden.")
        
        while True:
            try:
                # Benutzereingabe
                query = input("\nSie: ")
                if query.lower() in ["exit", "quit", "ende"]:
                    break
                
                print("\nVerarbeite Anfrage...")
                response = await self.process_query(query)
                
                print("\nGPT:")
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
    client = OpenAIMCPClient()
    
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

## Schlüsselkomponenten der OpenAI-Integration

### 1. Konvertierung von MCP-Tools zu OpenAI-Funktionen

OpenAI verwendet ein leicht anderes Format für Tools als das native MCP-Format. Die Konvertierung erfolgt wie folgt:

```python
openai_tools = [
    {
        "type": "function",
        "function": {
            "name": tool.name,
            "description": tool.description,
            "parameters": json.loads(tool.inputSchema)
        }
    }
    for tool in self.tools
]
```

### 2. Verarbeitung von Tool-Aufrufen

Die Tool-Aufrufe werden aus der OpenAI-Antwort extrahiert und an den MCP-Server gesendet:

```python
if message.tool_calls:
    for tool_call in message.tool_calls:
        tool_name = tool_call.function.name
        tool_args = json.loads(tool_call.function.arguments)
        
        # Tool-Aufruf
        tool_result = await self.session.call_tool(tool_name, tool_args)
```

### 3. Rückgabe der Tool-Ergebnisse an OpenAI

Die Ergebnisse der Tool-Aufrufe werden an OpenAI zurückgegeben, damit das Modell eine endgültige Antwort generieren kann:

```python
self.messages.append({
    "role": "tool",
    "tool_call_id": tool_call.id,
    "content": tool_result_str
})

# Weitere Antwort von OpenAI anfordern
response = await self.openai.chat.completions.create(
    model="gpt-4o",
    messages=self.messages
)
```

## Unterschiede zur Anthropic-Integration

1. **Format der Tools**: OpenAI verwendet ein eigenes Format für Tools, das vom MCP-Format abweicht. Die Konvertierung ist jedoch einfach.
2. **Nachrichtenformat**: OpenAI verwendet ein anderes Nachrichtenformat für Tool-Aufrufe und -Ergebnisse.
3. **System-Nachrichten**: OpenAI unterstützt system-Nachrichten, die für die Bereitstellung von Ressourceninformationen verwendet werden können.

## Anwendungsbeispiel: Integration mit dem Filesystem-Server

Hier ist ein konkretes Beispiel, wie Sie den OpenAI MCP-Client mit dem Filesystem-Server verwenden können:

```python
# Beispielskript zum Ausführen des Clients mit dem Filesystem-Server
import asyncio
from openai_mcp_integration import OpenAIMCPClient

async def run_with_filesystem():
    client = OpenAIMCPClient()
    
    try:
        # Mit dem Filesystem-Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/filesystem/server.py"
        await client.connect_to_server(script_path)
        
        # Beispielanfrage für Dateisystemoperationen
        response = await client.process_query(
            "Erstelle bitte eine neue Datei namens 'example.txt' im Verzeichnis '/projects/Desktop' mit dem Inhalt 'Hallo, Welt!' und liste dann den Inhalt des Verzeichnisses auf."
        )
        
        print("\nAntwort von GPT:")
        print(response)
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_with_filesystem())
```

Im nächsten Unterkapitel werden wir die Integration des MCP-SDK mit dem Ollama SDK betrachten.