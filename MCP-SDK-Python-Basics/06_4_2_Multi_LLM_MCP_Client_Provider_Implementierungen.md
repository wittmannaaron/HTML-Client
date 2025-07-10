# 6.4.2 Multi-LLM MCP-Client: Provider-Implementierungen

In diesem Unterkapitel untersuchen wir die spezifischen Implementierungen für jeden LLM-Provider im Multi-LLM-Client. Jeder Provider hat unterschiedliche Anforderungen und Fähigkeiten bei der Verwendung von Tools.

## Anthropic Claude-Implementierung

Die Anthropic-Implementierung nutzt die native Tool-Unterstützung von Claude:

```python
async def process_query_anthropic(self, query: str, model: str = "claude-3-opus-20240229") -> str:
    """Verarbeitet eine Anfrage mit Anthropic Claude"""
    messages = self.messages[LLMProvider.ANTHROPIC]
    
    # Anfrage zum Gesprächsverlauf hinzufügen
    messages.append({"role": "user", "content": query})
    
    # Lade verfügbare Ressourcen
    resource_contents = await self.get_resource_contents()
    
    # Resource-Inhalte zur Anfrage hinzufügen, wenn vorhanden
    if resource_contents:
        resource_message = "Verfügbare Systemressourcen:\n\n" + "\n\n".join(resource_contents)
        messages.append({"role": "user", "content": resource_message})
    
    # Anfrage an Claude senden
    response = await self.anthropic.messages.create(
        model=model,
        max_tokens=1500,
        messages=messages,
        tools=[{
            "name": tool.name,
            "description": tool.description,
            "input_schema": tool.inputSchema
        } for tool in self.tools]
    )
    
    # Antwort zum Gesprächsverlauf hinzufügen
    assistant_message = {"role": "assistant", "content": response.content[0].text}
    messages.append(assistant_message)
    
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
                messages.append({"role": "user", "content": result_message})
                
                # Weitere Antwort von Claude anfordern
                follow_up = await self.anthropic.messages.create(
                    model=model,
                    max_tokens=1500,
                    messages=messages
                )
                
                # Antwort zum Gesprächsverlauf hinzufügen
                assistant_message = {"role": "assistant", "content": follow_up.content[0].text}
                messages.append(assistant_message)
                
                # Antwort aktualisieren
                assistant_message["content"] = follow_up.content[0].text
                
            except Exception as e:
                error_message = f"Fehler bei Tool-Aufruf: {str(e)}"
                print(f"\n{error_message}")
                messages.append({"role": "user", "content": error_message})
    
    return assistant_message["content"]
```

Besonderheiten:
- Tools werden direkt in das `tools`-Feld der API-Anfrage übergeben
- Tool-Ergebnisse werden als Benutzernachrichten zum Kontext hinzugefügt
- Ein Folge-API-Aufruf wird getätigt, um das Tool-Ergebnis zu verarbeiten

## OpenAI-Implementierung

Die OpenAI-Implementierung nutzt die Function-Calling-Fähigkeit von GPT-Modellen:

```python
async def process_query_openai(self, query: str, model: str = "gpt-4o") -> str:
    """Verarbeitet eine Anfrage mit OpenAI"""
    messages = self.messages[LLMProvider.OPENAI]
    
    # Anfrage zum Gesprächsverlauf hinzufügen
    messages.append({"role": "user", "content": query})
    
    # Lade verfügbare Ressourcen
    resource_contents = await self.get_resource_contents()
    
    # Resource-Inhalte zur Anfrage hinzufügen, wenn vorhanden
    if resource_contents:
        resource_message = "Verfügbare Systemressourcen:\n\n" + "\n\n".join(resource_contents)
        messages.append({"role": "system", "content": resource_message})
    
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
        model=model,
        messages=messages,
        tools=openai_tools,
        tool_choice="auto"
    )
    
    # Antwort von OpenAI
    message = response.choices[0].message
    
    # Zum Gesprächsverlauf hinzufügen
    messages.append({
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
                messages.append({
                    "role": "tool",
                    "tool_call_id": tool_call.id,
                    "content": tool_result_str
                })
            except Exception as e:
                error_message = f"Fehler bei Tool-Aufruf: {str(e)}"
                messages.append({
                    "role": "tool",
                    "tool_call_id": tool_call.id,
                    "content": error_message
                })
        
        # Weitere Antwort von OpenAI anfordern
        response = await self.openai.chat.completions.create(
            model=model,
            messages=messages
        )
        
        message = response.choices[0].message
        
        # Antwort zum Gesprächsverlauf hinzufügen
        messages.append({
            "role": "assistant",
            "content": message.content
        })
    
    return message.content
```

Besonderheiten:
- MCP-Tools werden in das OpenAI-Function-Calling-Format konvertiert
- Tools werden mit `tool_choice="auto"` bereitgestellt, um dem Modell die Wahl zu überlassen
- Tool-Ergebnisse werden mit der speziellen Rolle `tool` und der `tool_call_id` zurückgegeben

## Ollama-Implementierung

Die Ollama-Implementierung verwendet eine textbasierte Emulation von Tools, da Ollama keine native Tool-Unterstützung bietet:

```python
async def process_query_ollama(self, query: str, model: str = "llama3") -> str:
    """Verarbeitet eine Anfrage mit Ollama"""
    # Resource-Inhalte abrufen
    resource_contents = await self.get_resource_contents()
    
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
```

Zusätzliche Hilfsmethoden für Ollama:

```python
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
            f"{self.ollama_endpoint}/api/generate",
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
```

Besonderheiten:
- Ein detaillierter System-Prompt erklärt dem Modell, wie es Tools verwenden soll
- Regex-Extraktion wird verwendet, um Tool-Aufrufe aus der Textantwort zu extrahieren
- Keine interne Konversationshistorie, stattdessen werden Kontextinformationen in jeder Anfrage mitgegeben

Im nächsten Unterkapitel betrachten wir die zentrale Steuerungslogik des Multi-LLM-Clients.