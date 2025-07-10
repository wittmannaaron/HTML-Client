# 6.3 MCP-Integration mit Ollama SDK

In diesem Unterkapitel werden wir uns mit der Integration des MCP-SDK mit lokalen Modellen über Ollama beschäftigen. Anders als Anthropic und OpenAI bietet Ollama keine direkte MCP-Unterstützung, aber wir können die Funktionalität durch strukturierte Ausgabe und Parsing emulieren.

## Einführung

Ollama ist eine beliebte Plattform für die Ausführung von Open-Source-LLMs lokal auf dem eigenen Rechner. Diese Modelle haben in der Regel keine native Unterstützung für Tools oder das MCP-Protokoll. Wir können jedoch eine emulierte Tool-Funktionalität implementieren, indem wir:

1. Ausführliche Anweisungen im System-Prompt bereitstellen
2. Ein spezielles Ausgabeformat für Tool-Aufrufe definieren
3. Die Ausgabe parsen und Tool-Aufrufe an den MCP-Server weiterleiten

Diese Methode ermöglicht es, lokale Modelle für MCP-Anwendungen zu nutzen, ohne dass sie speziell dafür trainiert wurden.

## Implementierung eines Ollama MCP-Clients

Hier ist ein vollständiges Beispiel für einen Client, der Ollama-Modelle mit MCP-Servern verbindet:

```python
# ollama_mcp_integration.py
import os
import asyncio
import json
import re
from typing import List, Dict, Any
from contextlib import AsyncExitStack
import httpx
from mcp import ClientSession, StdioServerParameters, Tool
from mcp.client.stdio import stdio_client

# Ollama-API-Endpunkt
OLLAMA_ENDPOINT = "http://localhost:11434"  # Standard-Endpunkt für Ollama

class OllamaMCPClient:
    def __init__(self):
        self.exit_stack = AsyncExitStack()
        self.session = None
        self.tools = []
        self.resources = []
        self.messages = []  # Gesprächsverlauf
        self.system_prompt = ""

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
        
        # System-Prompt mit Tool-Beschreibungen erstellen
        self.system_prompt = self._create_system_prompt()

    def _create_system_prompt(self) -> str:
        """Erstellt einen System-Prompt mit Tool-Beschreibungen"""
        prompt = "Du bist ein hilfreicher Assistent mit Zugriff auf verschiedene Tools.\n\n"
        
        # Tool-Beschreibungen hinzufügen
        prompt += "VERFÜGBARE TOOLS:\n\n"
        for tool in self.tools:
            prompt += f"Tool: {tool.name}\n"
            prompt += f"Beschreibung: {tool.description}\n"
            prompt += f"Parameter: {tool.inputSchema}\n\n"
        
        # Anweisungen für das Tool-Format
        prompt += """
        Wenn du ein Tool verwenden musst, formatiere deine Antwort wie folgt:

        TOOL: tool_name
        PARAMS: {"param1": "value1", "param2": "value2", ...}
        
        Gib deine Antwort erst nach dem Tool-Aufruf.
        """
        
        return prompt

    async def generate_with_ollama(self, model: str, prompt: str) -> Dict[str, Any]:
        """Anfrage an Ollama senden"""
        request_data = {
            "model": model,
            "prompt": prompt,
            "system": self.system_prompt,
            "stream": False,
        }
        
        async with httpx.AsyncClient() as client:
            response = await client.post(
                f"{OLLAMA_ENDPOINT}/api/generate",
                json=request_data,
                timeout=60.0  # Längeres Timeout für größere Antworten
            )
            
            if response.status_code != 200:
                raise Exception(f"Fehler bei Ollama-Anfrage: {response.text}")
            
            return response.json()

    def extract_tool_call(self, text: str) -> Dict[str, Any]:
        """Tool-Aufruf aus der Antwort extrahieren"""
        # Regex-Muster für Tool-Aufruf
        tool_pattern = re.compile(r'TOOL:\s*(\w+)', re.IGNORECASE)
        params_pattern = re.compile(r'PARAMS:\s*({.*?})(?:\n|$)', re.IGNORECASE | re.DOTALL)
        
        # Tool-Name und Parameter extrahieren
        tool_match = tool_pattern.search(text)
        params_match = params_pattern.search(text)
        
        if tool_match and params_match:
            tool_name = tool_match.group(1)
            params_json = params_match.group(1)
            
            try:
                params = json.loads(params_json)
                return {
                    "tool_name": tool_name,
                    "params": params,
                    "found": True
                }
            except json.JSONDecodeError:
                return {"found": False, "error": "JSON-Parsing-Fehler"}
        
        return {"found": False}

    async def process_query(self, query: str, model: str = "llama3") -> str:
        # Resource-Inhalte abrufen
        resource_contents = []
        for resource in self.resources:
            if "status" in resource.name or "system" in resource.name:
                try:
                    content, mime_type = await self.session.read_resource(resource.name)
                    resource_contents.append(f"Resource {resource.name}:\n{content}")
                except Exception as e:
                    print(f"Fehler beim Lesen der Resource {resource.name}: {str(e)}")
        
        # Resource-Inhalte zur Anfrage hinzufügen
        context = query
        if resource_contents:
            context = "Verfügbare Systemressourcen:\n\n" + "\n\n".join(resource_contents) + "\n\n" + query
        
        # Anfrage an Ollama senden
        response = await self.generate_with_ollama(model, context)
        result = response.get('response', '')
        
        print("\nAntwort von Ollama:")
        
        # Tool-Aufruf aus der Antwort extrahieren
        tool_call = self.extract_tool_call(result)
        
        if tool_call["found"]:
            tool_name = tool_call["tool_name"]
            tool_params = tool_call["params"]
            
            print(f"Verwende Tool: {tool_name}")
            print(f"Mit Parametern: {json.dumps(tool_params, indent=2)}")
            
            try:
                # Tool-Aufruf
                tool_result = await self.session.call_tool(tool_name, tool_params)
                print(f"\nTool-Ergebnis: {tool_result}")
                
                # Ergebnis zurück an Ollama senden
                follow_up = await self.generate_with_ollama(
                    model,
                    f"{context}\n\nTool-Ergebnis für {tool_name}:\n{tool_result}"
                )
                
                return follow_up.get('response', '')
            except Exception as e:
                error_message = f"Fehler bei Tool-Aufruf: {str(e)}"
                print(f"\n{error_message}")
                return f"{result}\n\n{error_message}"
        
        return result

    async def interactive_chat(self, model: str = "llama3"):
        print(f"=== Interaktiver Ollama MCP-Chat (Modell: {model}) ===")
        print("Geben Sie 'exit' ein, um den Chat zu beenden.")
        print("Geben Sie 'model:modellname' ein, um das Modell zu wechseln.")
        
        current_model = model
        
        while True:
            try:
                # Benutzereingabe
                query = input("\nSie: ")
                if query.lower() in ["exit", "quit", "ende"]:
                    break
                
                # Modellwechsel
                if query.lower().startswith("model:"):
                    current_model = query.split(":", 1)[1].strip()
                    print(f"Modell gewechselt zu: {current_model}")
                    continue
                
                print("\nVerarbeite Anfrage...")
                response = await self.process_query(query, current_model)
                
                print("\nOllama:")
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
    client = OllamaMCPClient()
    
    try:
        # Skriptpfad vom Benutzer abfragen
        script_path = input("Pfad zum MCP-Server-Skript: ")
        
        # Mit dem Server verbinden
        await client.connect_to_server(script_path)
        
        # Modell vom Benutzer abfragen
        model = input("Ollama-Modell (leer für 'llama3'): ") or "llama3"
        
        # Interaktiven Chat starten
        await client.interactive_chat(model)
    finally:
        # Ressourcen freigeben
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(main())
```

## Schlüsselkomponenten der Ollama-Integration

### 1. System-Prompt für Tool-Anweisungen

Da Ollama-Modelle nicht für MCP-Tools trainiert sind, erstellen wir einen detaillierten System-Prompt, der dem Modell beibringt, wie es Tools verwenden kann:

```python
def _create_system_prompt(self) -> str:
    prompt = "Du bist ein hilfreicher Assistent mit Zugriff auf verschiedene Tools.\n\n"
    
    # Tool-Beschreibungen hinzufügen
    prompt += "VERFÜGBARE TOOLS:\n\n"
    for tool in self.tools:
        prompt += f"Tool: {tool.name}\n"
        prompt += f"Beschreibung: {tool.description}\n"
        prompt += f"Parameter: {tool.inputSchema}\n\n"
    
    # Anweisungen für das Tool-Format
    prompt += """
    Wenn du ein Tool verwenden musst, formatiere deine Antwort wie folgt:

    TOOL: tool_name
    PARAMS: {"param1": "value1", "param2": "value2", ...}
    
    Gib deine Antwort erst nach dem Tool-Aufruf.
    """
    
    return prompt
```

### 2. Extraktion von Tool-Aufrufen aus der Antwort

Im Gegensatz zu OpenAI und Anthropic, die Tools direkt unterstützen, müssen wir bei Ollama den Tool-Aufruf aus der Textantwort extrahieren:

```python
def extract_tool_call(self, text: str) -> Dict[str, Any]:
    # Regex-Muster für Tool-Aufruf
    tool_pattern = re.compile(r'TOOL:\s*(\w+)', re.IGNORECASE)
    params_pattern = re.compile(r'PARAMS:\s*({.*?})(?:\n|$)', re.IGNORECASE | re.DOTALL)
    
    # Tool-Name und Parameter extrahieren
    tool_match = tool_pattern.search(text)
    params_match = params_pattern.search(text)
    
    if tool_match and params_match:
        tool_name = tool_match.group(1)
        params_json = params_match.group(1)
        
        try:
            params = json.loads(params_json)
            return {
                "tool_name": tool_name,
                "params": params,
                "found": True
            }
        except json.JSONDecodeError:
            return {"found": False, "error": "JSON-Parsing-Fehler"}
    
    return {"found": False}
```

### 3. Tool-Aufrufe und Ergebnisverarbeitung

Nachdem ein Tool-Aufruf identifiziert wurde, führen wir ihn aus und senden das Ergebnis zurück an das Modell:

```python
if tool_call["found"]:
    tool_name = tool_call["tool_name"]
    tool_params = tool_call["params"]
    
    # Tool-Aufruf
    tool_result = await self.session.call_tool(tool_name, tool_params)
    
    # Ergebnis zurück an Ollama senden
    follow_up = await self.generate_with_ollama(
        model,
        f"{context}\n\nTool-Ergebnis für {tool_name}:\n{tool_result}"
    )
```

## Herausforderungen und Limitierungen

Die Ollama-Integration bringt einige Herausforderungen und Limitierungen mit sich:

1. **Instruktionsbefolgung**: Nicht alle Ollama-Modelle sind gleich gut darin, Instruktionen genau zu befolgen. Größere Modelle wie Llama 3 70B oder Mistral Large funktionieren in der Regel besser.

2. **JSON-Parsing**: Offene Modelle können manchmal ungültiges JSON generieren, was zu Parsing-Fehlern führt.

3. **Multi-Turn-Konversationen**: Der Client implementiert keine vollständige Konversationshistorie, da jede Anfrage separat verarbeitet wird.

4. **Latenz**: Da zwei separate Modellanfragen erforderlich sind (eine für den Tool-Aufruf, eine für die Verarbeitung des Ergebnisses), kann die Latenz höher sein als bei nativen MCP-Integrationen.

## Verbesserungsmöglichkeiten

Die Ollama-Integration könnte auf folgende Weise verbessert werden:

1. **Konversationshistorie**: Implementierung einer Konversationshistorie für natürlichere Multi-Turn-Konversationen.

2. **JSON-Reparatur**: Automatische Reparatur von ungültigem JSON, das vom Modell generiert wird.

3. **Erweiterte Fehlerbehandlung**: Bessere Fehlerbehandlung und Wiederholungslogik für fehlgeschlagene Tool-Aufrufe.

4. **Parallelisierung**: Tool-Aufrufe parallel ausführen, wenn mehrere Tools in einer einzigen Antwort aufgerufen werden.

## Anwendungsbeispiel mit dem SQLite-Server

Hier ist ein konkretes Beispiel, wie Sie den Ollama MCP-Client mit dem SQLite-Server verwenden können:

```python
# Beispielskript zum Ausführen des Clients mit dem SQLite-Server
import asyncio
from ollama_mcp_integration import OllamaMCPClient

async def run_with_sqlite():
    client = OllamaMCPClient()
    
    try:
        # Mit dem SQLite-Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py"
        await client.connect_to_server(script_path)
        
        # Beispielanfragen für Datenbankoperationen
        queries = [
            "Erstelle eine Tabelle 'products' mit Spalten für id, name, price und stock",
            "Füge einige Beispielprodukte in die Tabelle ein",
            "Zeige mir alle Produkte, die teurer als 50 Euro sind",
            "Berechne den Durchschnittspreis der Produkte"
        ]
        
        # Modell festlegen
        model = "llama3:70b"  # Oder ein anderes verfügbares Modell
        
        # Anfragen sequentiell verarbeiten
        for query in queries:
            print(f"\n\n--- Anfrage: {query}")
            response = await client.process_query(query, model)
            print("\nAntwort:")
            print(response)
            
            # Kurze Pause zwischen den Anfragen
            await asyncio.sleep(1)
            
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_with_sqlite())
```

Im nächsten Unterkapitel werden wir einen Multi-LLM-Client implementieren, der alle drei LLM-Anbieter in einer einzigen Anwendung unterstützt.