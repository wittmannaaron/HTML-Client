# 3. MCP-Client erstellen

In diesem Kapitel lernen Sie, wie Sie einen MCP-Client erstellen, der mit MCP-Servern kommunizieren und ein LLM für die Verarbeitung von Anfragen verwenden kann.

## Voraussetzungen

Für dieses Kapitel benötigen Sie:
- Das MCP-Python-SDK
- Eine API-Schlüssel für ein LLM (z.B. Anthropic Claude)
- Einen MCP-Server, mit dem Sie verbinden möchten

## Grundkonzept eines MCP-Clients

Ein MCP-Client:
1. Verbindet sich mit einem oder mehreren MCP-Servern
2. Listet verfügbare Tools und Ressourcen auf
3. Ermöglicht die Kommunikation zwischen dem Benutzer und einem LLM
4. Führt Tool-Aufrufe aus, die das LLM anfordert
5. Verarbeitet die Ergebnisse und gibt sie an das LLM und den Benutzer zurück

## Einfachen MCP-Client implementieren

Hier ist ein einfacher MCP-Client, der Anthropic Claude verwendet:

```python
# simple_client.py
import os
import asyncio
from dotenv import load_dotenv
from anthropic import AsyncAnthropic
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

async def main():
    # Anthropic-Client initialisieren
    anthropic = AsyncAnthropic(api_key=os.environ.get("ANTHROPIC_API_KEY"))
    
    # Server-Parameter für stdio-Verbindung erstellen
    server_params = StdioServerParameters(
        command="python",  # Ausführbare Datei
        args=["path/to/your/server.py"],  # Pfad zum Server-Skript
    )
    
    # Mit dem Server verbinden
    async with stdio_client(server_params) as (read, write):
        async with ClientSession(read, write) as session:
            # Verbindung initialisieren
            await session.initialize()
            
            # Verfügbare Tools auflisten
            tools = await session.list_tools()
            print(f"Verfügbare Tools: {[tool.name for tool in tools.tools]}")
            
            # Benutzereingabe
            user_query = input("Ihre Frage: ")
            
            # Anfrage an Claude senden
            message = await anthropic.messages.create(
                model="claude-3-opus-20240229",
                max_tokens=1000,
                messages=[
                    {"role": "user", "content": user_query}
                ],
                tools=[{
                    "name": tool.name,
                    "description": tool.description,
                    "input_schema": tool.inputSchema
                } for tool in tools.tools]
            )
            
            # Tool-Aufrufe verarbeiten
            if message.tool_use:
                for tool_use in message.tool_use:
                    print(f"Verwende Tool: {tool_use.name}")
                    tool_result = await session.call_tool(
                        tool_use.name, 
                        tool_use.input
                    )
                    print(f"Tool-Ergebnis: {tool_result}")
                    
                    # Ergebnis zurück an Claude senden
                    message = await anthropic.messages.create(
                        model="claude-3-opus-20240229",
                        max_tokens=1000,
                        messages=[
                            {"role": "user", "content": user_query},
                            {"role": "assistant", "content": message.content[0].text},
                            {"role": "user", "content": f"Tool-Ergebnis: {tool_result}"}
                        ]
                    )
            
            # Endgültige Antwort anzeigen
            print("\nAntwort von Claude:")
            print(message.content[0].text)

if __name__ == "__main__":
    asyncio.run(main())
```

## Vollständiger interaktiver MCP-Client

Der folgende Client bietet eine interaktive Chat-Schnittstelle und unterstützt mehrere Werkzeugaufrufe:

```python
# interactive_client.py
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

class MCPClient:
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
        print(f"Verbunden mit Server: {len(self.tools)} Tools verfügbar")

    async def process_query(self, query: str) -> str:
        # Anfrage zum Gesprächsverlauf hinzufügen
        self.messages.append({"role": "user", "content": query})
        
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
        print("=== Interaktiver MCP-Chat ===")
        print("Geben Sie 'exit' ein, um den Chat zu beenden.")
        
        while True:
            try:
                # Benutzereingabe
                query = input("\nSie: ")
                if query.lower() in ["exit", "quit", "ende"]:
                    break
                
                print("\nVerarbeite Anfrage...")
                response = await self.process_query(query)
                
                print("\nAssistent:")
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
    client = MCPClient()
    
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

## Integration mit OpenAI SDK

Hier ist ein Beispiel für die Integration von MCP mit dem OpenAI SDK:

```python
# openai_mcp_client.py
import os
import asyncio
import json
from dotenv import load_dotenv
from openai import AsyncOpenAI
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

async def main():
    # OpenAI-Client initialisieren
    openai = AsyncOpenAI(api_key=os.environ.get("OPENAI_API_KEY"))
    
    # Server-Parameter für stdio-Verbindung erstellen
    server_params = StdioServerParameters(
        command="python",
        args=["path/to/your/server.py"],
    )
    
    # Mit dem Server verbinden
    async with stdio_client(server_params) as (read, write):
        async with ClientSession(read, write) as session:
            # Verbindung initialisieren
            await session.initialize()
            
            # Verfügbare Tools auflisten
            tools_result = await session.list_tools()
            tools = tools_result.tools
            
            # Benutzereingabe
            user_query = input("Ihre Frage: ")
            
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
                for tool in tools
            ]
            
            # Anfrage an OpenAI senden
            response = await openai.chat.completions.create(
                model="gpt-4-turbo",
                messages=[
                    {"role": "user", "content": user_query}
                ],
                tools=openai_tools,
                tool_choice="auto"
            )
            
            message = response.choices[0].message
            
            # Tool-Aufrufe verarbeiten
            if message.tool_calls:
                for tool_call in message.tool_calls:
                    tool_name = tool_call.function.name
                    tool_args = json.loads(tool_call.function.arguments)
                    
                    print(f"Verwende Tool: {tool_name}")
                    print(f"Mit Argumenten: {json.dumps(tool_args, indent=2)}")
                    
                    # Tool-Aufruf
                    tool_result = await session.call_tool(tool_name, tool_args)
                    print(f"Tool-Ergebnis: {tool_result}")
                    
                    # Ergebnis zurück an OpenAI senden
                    response = await openai.chat.completions.create(
                        model="gpt-4-turbo",
                        messages=[
                            {"role": "user", "content": user_query},
                            message,
                            {
                                "role": "tool",
                                "tool_call_id": tool_call.id,
                                "content": str(tool_result)
                            }
                        ]
                    )
                    
                    message = response.choices[0].message
            
            # Endgültige Antwort anzeigen
            print("\nAntwort von GPT:")
            print(message.content)

if __name__ == "__main__":
    asyncio.run(main())
```

## Integration mit Ollama SDK

Hier ist ein Beispiel für die Integration von MCP mit dem Ollama SDK:

```python
# ollama_mcp_client.py
import os
import asyncio
import json
from typing import List, Dict, Any
import httpx
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# Ollama-API-Endpunkt
OLLAMA_ENDPOINT = "http://localhost:11434"  # Standard-Endpunkt für Ollama

async def generate_with_ollama(
    model: str,
    prompt: str,
    tools: List[Dict[str, Any]] = None,
    system_prompt: str = None
) -> Dict[str, Any]:
    """Anfrage an Ollama senden"""
    request_data = {
        "model": model,
        "prompt": prompt,
        "stream": False,
    }
    
    # System-Prompt hinzufügen, wenn vorhanden
    if system_prompt:
        request_data["system"] = system_prompt
    
    # Tools-Information hinzufügen, wenn vorhanden
    if tools:
        tools_description = "Verfügbare Tools:\n"
        for tool in tools:
            tools_description += f"- {tool['name']}: {tool['description']}\n"
            tools_description += f"  Parameter: {json.dumps(tool['parameters'], indent=2)}\n\n"
        
        # Tools in den System-Prompt integrieren
        if system_prompt:
            request_data["system"] = system_prompt + "\n\n" + tools_description
        else:
            request_data["system"] = tools_description
    
    async with httpx.AsyncClient() as client:
        response = await client.post(
            f"{OLLAMA_ENDPOINT}/api/generate",
            json=request_data
        )
        
        if response.status_code != 200:
            raise Exception(f"Fehler bei Ollama-Anfrage: {response.text}")
        
        return response.json()

async def main():
    # Server-Parameter für stdio-Verbindung erstellen
    server_params = StdioServerParameters(
        command="python",
        args=["path/to/your/server.py"],
    )
    
    # Mit dem Server verbinden
    async with stdio_client(server_params) as (read, write):
        async with ClientSession(read, write) as session:
            # Verbindung initialisieren
            await session.initialize()
            
            # Verfügbare Tools auflisten
            tools_result = await session.list_tools()
            tools = tools_result.tools
            
            # Tools für Ollama vorbereiten
            ollama_tools = [
                {
                    "name": tool.name,
                    "description": tool.description,
                    "parameters": json.loads(tool.inputSchema)
                }
                for tool in tools
            ]
            
            # Benutzereingabe
            user_query = input("Ihre Frage: ")
            
            # System-Prompt mit Tool-Anweisungen
            system_prompt = """
            Du bist ein hilfreicher Assistent mit Zugriff auf verschiedene Tools. 
            Wenn du ein Tool verwenden musst, gib bitte eine Antwort im folgenden Format:
            
            TOOL: tool_name
            PARAMS: {"param1": "value1", "param2": "value2", ...}
            
            Gib deine Antwort erst nach dem Tool-Aufruf.
            """
            
            # Anfrage an Ollama senden
            response = await generate_with_ollama(
                model="llama3",  # oder ein anderes Modell in Ollama
                prompt=user_query,
                tools=ollama_tools,
                system_prompt=system_prompt
            )
            
            # Antwort analysieren
            result = response.get('response', '')
            print("\nAntwort von Ollama:")
            
            # Tool-Aufruf aus der Antwort extrahieren
            if "TOOL:" in result:
                lines = result.split("\n")
                tool_line = None
                params_line = None
                
                for i, line in enumerate(lines):
                    if line.startswith("TOOL:"):
                        tool_line = line.replace("TOOL:", "").strip()
                    elif line.startswith("PARAMS:"):
                        params_line = line.replace("PARAMS:", "").strip()
                
                if tool_line and params_line:
                    try:
                        tool_params = json.loads(params_line)
                        
                        print(f"Verwende Tool: {tool_line}")
                        print(f"Mit Parametern: {json.dumps(tool_params, indent=2)}")
                        
                        # Tool-Aufruf
                        tool_result = await session.call_tool(tool_line, tool_params)
                        print(f"\nTool-Ergebnis: {tool_result}")
                        
                        # Ergebnis zurück an Ollama senden
                        follow_up = await generate_with_ollama(
                            model="llama3",
                            prompt=f"{user_query}\n\nTool-Ergebnis: {tool_result}",
                            system_prompt=system_prompt
                        )
                        
                        print("\nEndgültige Antwort:")
                        print(follow_up.get('response', ''))
                    except json.JSONDecodeError:
                        print("Fehler beim Parsen der Tool-Parameter.")
                else:
                    print(result)
            else:
                print(result)

if __name__ == "__main__":
    asyncio.run(main())
```

Im nächsten Kapitel werden wir uns mit den MCP-Servern für SQLite und Filesystem befassen, die im lokalen Verzeichnis bereits vorhanden sind.