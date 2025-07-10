# 6.4.1 Multi-LLM MCP-Client: Einführung

In diesem Unterkapitel stellen wir einen umfassenden Multi-LLM-Client vor, der die Integration mit Anthropic, OpenAI und Ollama in einer einzigen Anwendung ermöglicht. Dies bietet Flexibilität bei der Auswahl des passenden LLM-Anbieters für verschiedene Anwendungsfälle.

## Vorteile eines Multi-LLM-Clients

Ein Multi-LLM-Client bietet mehrere Vorteile:

1. **Flexibilität**: Wechseln zwischen verschiedenen LLM-Anbietern je nach Anforderung und Stärken
2. **Ausfallsicherheit**: Ausweichen auf alternative Anbieter bei Ausfällen oder API-Limits
3. **Kostenoptimierung**: Nutzung kostengünstiger Alternativen für einfache Aufgaben
4. **Vergleichsmöglichkeiten**: Direkter Vergleich der Leistung verschiedener Modelle bei identischen Aufgaben

Unser Multi-LLM-Client kombiniert die Integrationen aus den vorherigen Unterkapiteln in einer einheitlichen Schnittstelle.

## Grundstruktur des Multi-LLM-Clients

Die Grundstruktur des Multi-LLM-Clients besteht aus:

```python
class LLMProvider(str, Enum):
    ANTHROPIC = "anthropic"
    OPENAI = "openai"
    OLLAMA = "ollama"

class MultiLLMMCPClient:
    def __init__(self):
        self.exit_stack = AsyncExitStack()
        self.anthropic = AsyncAnthropic(api_key=os.environ.get("ANTHROPIC_API_KEY"))
        self.openai = AsyncOpenAI(api_key=os.environ.get("OPENAI_API_KEY"))
        self.ollama_endpoint = os.environ.get("OLLAMA_ENDPOINT", "http://localhost:11434")
        
        self.session = None
        self.tools = []
        self.resources = []
        self.messages = {
            LLMProvider.ANTHROPIC: [],
            LLMProvider.OPENAI: [],
            LLMProvider.OLLAMA: []
        }
        self.system_prompt = ""
```

Der Client initialisiert:

1. Die verschiedenen LLM-SDK-Clients (Anthropic, OpenAI, und eine Verbindung zu Ollama)
2. Separate Gesprächsverläufe für jeden Provider
3. Einen System-Prompt für Ollama (der keine native Tool-Unterstützung hat)

## MCP-Server-Verbindung

Der Multi-LLM-Client stellt eine Verbindung zu einem MCP-Server her:

```python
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
    
    # System-Prompt für Ollama erstellen
    self.system_prompt = self._create_system_prompt()
```

Diese Methode:
1. Erstellt die passenden Server-Parameter basierend auf dem Dateityp
2. Stellt eine Verbindung zum MCP-Server her
3. Listet verfügbare Tools und Resources auf
4. Erstellt einen System-Prompt für Ollama, der die verfügbaren Tools beschreibt

## Ressourcenmanagement

Der Client lädt Ressourcen vom MCP-Server:

```python
async def get_resource_contents(self) -> List[str]:
    """Lädt verfügbare Ressourcen"""
    resource_contents = []
    for resource in self.resources:
        if "status" in resource.name or "system" in resource.name:
            try:
                content, mime_type = await self.session.read_resource(resource.name)
                resource_contents.append(f"Resource {resource.name}:\n{content}")
            except Exception as e:
                print(f"Fehler beim Lesen der Resource {resource.name}: {str(e)}")
    return resource_contents
```

Diese Methode:
1. Durchläuft alle verfügbaren Ressourcen
2. Liest Ressourcen, die Status- oder Systeminformationen enthalten
3. Formatiert sie für die Verwendung im LLM-Kontext

Im nächsten Unterkapitel werden wir die spezifischen Provider-Implementierungen im Detail betrachten.