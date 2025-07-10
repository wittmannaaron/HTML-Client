# 6.4.3 Multi-LLM MCP-Client: Steuerungslogik

In diesem Unterkapitel betrachten wir die zentrale Steuerungslogik des Multi-LLM-Clients, die das Umschalten zwischen verschiedenen Providern und die interaktive Nutzung ermöglicht.

## Provider-Dispatcher

Die zentrale `process_query`-Methode dient als Dispatcher, der eingehende Anfragen an den richtigen Provider weiterleitet:

```python
async def process_query(self, query: str, provider: LLMProvider, model: Optional[str] = None) -> str:
    """Verarbeitet eine Anfrage mit dem angegebenen Provider"""
    if provider == LLMProvider.ANTHROPIC:
        return await self.process_query_anthropic(query, model or "claude-3-opus-20240229")
    elif provider == LLMProvider.OPENAI:
        return await self.process_query_openai(query, model or "gpt-4o")
    elif provider == LLMProvider.OLLAMA:
        return await self.process_query_ollama(query, model or "llama3")
    else:
        raise ValueError(f"Unbekannter Provider: {provider}")
```

Diese Methode:
1. Nimmt eine Benutzeranfrage entgegen
2. Bestimmt das zu verwendende Modell (falls nicht angegeben, wird ein Standard-Modell verwendet)
3. Leitet die Anfrage an die passende provider-spezifische Methode weiter

## Interaktiver Chat-Modus

Der interaktive Chat-Modus ermöglicht es Benutzern, mit dem System zu interagieren und zwischen verschiedenen Providern und Modellen zu wechseln:

```python
async def interactive_chat(self, initial_provider: LLMProvider = LLMProvider.ANTHROPIC, initial_model: Optional[str] = None):
    """Startet einen interaktiven Chat mit dem angegebenen Provider"""
    print(f"=== Interaktiver Multi-LLM MCP-Chat ===")
    print("Geben Sie 'exit' ein, um den Chat zu beenden.")
    print("Geben Sie 'provider:name' ein, um den Provider zu wechseln (anthropic, openai, ollama).")
    print("Geben Sie 'model:name' ein, um das Modell zu wechseln.")
    
    current_provider = initial_provider
    current_model = initial_model
    
    while True:
        try:
            # Benutzereingabe
            query = input(f"\nSie ({current_provider}): ")
            if query.lower() in ["exit", "quit", "ende"]:
                break
            
            # Provider-Wechsel
            if query.lower().startswith("provider:"):
                provider_name = query.split(":", 1)[1].strip()
                try:
                    current_provider = LLMProvider(provider_name.lower())
                    print(f"Provider gewechselt zu: {current_provider}")
                    continue
                except ValueError:
                    print(f"Unbekannter Provider: {provider_name}")
                    print(f"Verfügbare Provider: {', '.join(p.value for p in LLMProvider)}")
                    continue
            
            # Modell-Wechsel
            if query.lower().startswith("model:"):
                current_model = query.split(":", 1)[1].strip()
                print(f"Modell gewechselt zu: {current_model}")
                continue
            
            print("\nVerarbeite Anfrage...")
            response = await self.process_query(query, current_provider, current_model)
            
            print(f"\n{current_provider.capitalize()}:")
            print(response)
            
        except KeyboardInterrupt:
            print("\nBeende Chat...")
            break
        except Exception as e:
            print(f"\nFehler: {str(e)}")
```

Besonderheiten:
- Der interaktive Modus zeigt den aktuellen Provider im Eingabeaufforderungstext an
- Spezielle Befehle für Provider- und Modellwechsel werden abgefangen
- Fehlerbehandlung für unbekannte Provider und andere Ausnahmen

## Hauptprogramm

Die Hauptprogrammlogik initialisiert den Client, verbindet ihn mit einem Server und startet den interaktiven Chat:

```python
async def main():
    client = MultiLLMMCPClient()
    
    try:
        # Skriptpfad vom Benutzer abfragen
        script_path = input("Pfad zum MCP-Server-Skript: ")
        
        # Mit dem Server verbinden
        await client.connect_to_server(script_path)
        
        # Provider vom Benutzer abfragen
        provider_input = input(f"Provider (leer für 'anthropic', verfügbar: {', '.join(p.value for p in LLMProvider)}): ").lower() or "anthropic"
        try:
            provider = LLMProvider(provider_input)
        except ValueError:
            print(f"Unbekannter Provider: {provider_input}, verwende anthropic")
            provider = LLMProvider.ANTHROPIC
        
        # Modell vom Benutzer abfragen
        model = input(f"Modell (leer für Standard-Modell des Providers): ") or None
        
        # Interaktiven Chat starten
        await client.interactive_chat(provider, model)
    finally:
        # Ressourcen freigeben
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(main())
```

Diese Hauptfunktion:
1. Initialisiert den Multi-LLM-Client
2. Fragt den Benutzer nach dem MCP-Server-Skriptpfad
3. Stellt eine Verbindung zum MCP-Server her
4. Fragt den Benutzer nach dem gewünschten Provider und Modell
5. Startet den interaktiven Chat-Modus
6. Stellt sicher, dass Ressourcen ordnungsgemäß freigegeben werden

## Ressourcenbereinigung

Der Client implementiert eine `cleanup`-Methode, um sicherzustellen, dass alle Ressourcen ordnungsgemäß freigegeben werden:

```python
async def cleanup(self):
    await self.exit_stack.aclose()
    print("Verbindungen geschlossen.")
```

Diese Methode:
1. Schließt alle Verbindungen im Exit-Stack
2. Informiert den Benutzer über den erfolgreichen Abschluss

Die Verwendung eines AsyncExitStack stellt sicher, dass alle Ressourcen ordnungsgemäß freigegeben werden, auch wenn Ausnahmen auftreten.

Im nächsten Unterkapitel werden wir konkrete Anwendungsbeispiele für den Multi-LLM-Client betrachten.