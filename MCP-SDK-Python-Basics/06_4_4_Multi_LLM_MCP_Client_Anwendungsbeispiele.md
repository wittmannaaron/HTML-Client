# 6.4.4 Multi-LLM MCP-Client: Anwendungsbeispiele

In diesem Unterkapitel stellen wir praktische Anwendungsbeispiele für den Multi-LLM-Client vor. Diese Beispiele zeigen, wie der Client in realen Szenarien eingesetzt werden kann.

## Beispiel 1: Performance-Vergleich verschiedener Modelle

Der Multi-LLM-Client kann verwendet werden, um die Performance verschiedener Modelle bei identischen Aufgaben zu vergleichen:

```python
# performance_comparison.py
import asyncio
from multi_llm_mcp_client import MultiLLMMCPClient, LLMProvider

async def run_performance_comparison():
    client = MultiLLMMCPClient()
    
    try:
        # Mit dem Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py"
        await client.connect_to_server(script_path)
        
        # Testanfragen
        queries = [
            "Erstelle eine Tabelle 'employees' mit Spalten für id, name, department und salary",
            "Füge 5 Beispielmitarbeiter mit verschiedenen Gehältern ein",
            "Berechne das durchschnittliche Gehalt pro Abteilung"
        ]
        
        # Ausgewählte Modelle
        models = {
            LLMProvider.ANTHROPIC: "claude-3-opus-20240229",
            LLMProvider.OPENAI: "gpt-4o",
            LLMProvider.OLLAMA: "llama3:70b"
        }
        
        # Vergleich durchführen
        results = {}
        
        for provider, model in models.items():
            print(f"\n=== Testing {provider} with {model} ===")
            provider_results = []
            
            for i, query in enumerate(queries):
                print(f"\nQuery {i+1}: {query}")
                
                start_time = asyncio.get_event_loop().time()
                response = await client.process_query(query, provider, model)
                end_time = asyncio.get_event_loop().time()
                
                execution_time = end_time - start_time
                
                print(f"Response time: {execution_time:.2f}s")
                print(f"Response: {response[:100]}...")
                
                provider_results.append({
                    "query": query,
                    "execution_time": execution_time,
                    "response": response
                })
            
            results[provider.value] = provider_results
        
        # Ergebnisse zusammenfassen
        print("\n=== Performance Summary ===")
        for provider, provider_results in results.items():
            total_time = sum(result["execution_time"] for result in provider_results)
            avg_time = total_time / len(provider_results)
            print(f"{provider}: Average response time: {avg_time:.2f}s")
            
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_performance_comparison())
```

Dieses Beispiel:
1. Führt eine Reihe von SQL-bezogenen Anfragen aus
2. Testet jede Anfrage mit verschiedenen Modellen
3. Misst die Ausführungszeit und vergleicht die Ergebnisse

## Beispiel 2: Kostenoptimierter Einsatz

Der Multi-LLM-Client kann für einen kostenoptimierten Einsatz konfiguriert werden, bei dem einfache Anfragen an kostengünstigere Modelle delegiert werden:

```python
# cost_optimized_usage.py
import asyncio
import re
from multi_llm_mcp_client import MultiLLMMCPClient, LLMProvider

class CostOptimizedClient(MultiLLMMCPClient):
    async def process_query_cost_optimized(self, query: str) -> str:
        """Verarbeitet eine Anfrage mit optimaler Kosten-/Leistungsabwägung"""
        # Einfachheitsmetrik berechnen (Beispielimplementierung)
        complexity_score = self._calculate_query_complexity(query)
        
        # Provider basierend auf Komplexität auswählen
        if complexity_score < 3:
            # Einfache Anfrage -> lokales Modell
            print(f"Komplexität: {complexity_score} (niedrig) -> Verwende Ollama")
            return await self.process_query_ollama(query, "llama3")
        elif complexity_score < 7:
            # Mittlere Komplexität -> GPT
            print(f"Komplexität: {complexity_score} (mittel) -> Verwende OpenAI")
            return await self.process_query_openai(query, "gpt-4o")
        else:
            # Hohe Komplexität -> Claude
            print(f"Komplexität: {complexity_score} (hoch) -> Verwende Anthropic")
            return await self.process_query_anthropic(query, "claude-3-opus-20240229")
    
    def _calculate_query_complexity(self, query: str) -> int:
        """Berechnet eine einfache Komplexitätsmetrik für die Anfrage"""
        # Einfache Heuristiken zur Komplexitätsschätzung
        complexity = 0
        
        # Länge der Anfrage
        if len(query) > 300:
            complexity += 3
        elif len(query) > 100:
            complexity += 1
        
        # Anzahl der Sätze
        sentences = re.split(r'[.!?]+', query)
        complexity += min(len(sentences), 5)
        
        # Komplexere Anfragen
        if "analysiere" in query.lower() or "analyze" in query.lower():
            complexity += 2
        if "vergleiche" in query.lower() or "compare" in query.lower():
            complexity += 2
        if "erkläre" in query.lower() or "explain" in query.lower():
            complexity += 1
        
        # Datenbank-Operationen
        if "join" in query.lower() or "group by" in query.lower():
            complexity += 3
        if "select" in query.lower() or "insert" in query.lower():
            complexity += 1
        
        return complexity

async def run_cost_optimized():
    client = CostOptimizedClient()
    
    try:
        # Mit dem Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py"
        await client.connect_to_server(script_path)
        
        # Verschiedene Komplexitätsstufen testen
        queries = [
            "Liste alle Tabellen auf",  # Einfach
            "Erstelle eine neue Tabelle mit dem Namen products und füge einige Beispielprodukte hinzu",  # Mittel
            "Analysiere die Verkaufsdaten, finde Trends über die letzten 6 Monate und erstelle eine zusammenfassende Statistik mit den Haupteinflussfaktoren für unser Umsatzwachstum"  # Komplex
        ]
        
        for query in queries:
            print(f"\n=== Verarbeite Anfrage: {query} ===")
            response = await client.process_query_cost_optimized(query)
            print(f"\nAntwort:\n{response[:200]}...")
            
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_cost_optimized())
```

Dieses Beispiel:
1. Berechnet eine Komplexitätsmetrik für jede Anfrage
2. Wählt basierend auf der Komplexität den passenden Provider aus
3. Optimiert die Kosten, indem einfachere Anfragen an kostengünstigere Modelle delegiert werden

## Beispiel 3: Ausfallsicherheit durch automatisches Failover

Der Multi-LLM-Client kann mit Ausfallsicherheit erweitert werden, indem bei Fehlern automatisch auf alternative Provider ausgewichen wird:

```python
# failover_client.py
import asyncio
import time
from multi_llm_mcp_client import MultiLLMMCPClient, LLMProvider

class FailoverMCPClient(MultiLLMMCPClient):
    async def process_query_with_failover(self, query: str, providers=None):
        """Verarbeitet eine Anfrage mit automatischem Failover"""
        if providers is None:
            # Standard-Reihenfolge: Anthropic -> OpenAI -> Ollama
            providers = [
                (LLMProvider.ANTHROPIC, "claude-3-opus-20240229"),
                (LLMProvider.OPENAI, "gpt-4o"),
                (LLMProvider.OLLAMA, "llama3")
            ]
        
        last_error = None
        
        for provider, model in providers:
            try:
                print(f"Versuche Provider: {provider} mit Modell: {model}")
                result = await self.process_query(query, provider, model)
                print(f"Erfolgreich mit {provider}")
                return {
                    "result": result,
                    "provider": provider,
                    "model": model
                }
            except Exception as e:
                print(f"Fehler mit {provider}: {str(e)}")
                last_error = e
                # Kurze Pause zwischen Versuchen
                await asyncio.sleep(1)
                continue
        
        # Alle Provider fehlgeschlagen
        raise Exception(f"Alle Provider fehlgeschlagen. Letzter Fehler: {str(last_error)}")

async def simulate_api_failure(client, query, provider, model):
    """Simuliert einen API-Ausfall für Demo-Zwecke"""
    if provider == LLMProvider.ANTHROPIC:
        # Anthropic-API-Ausfall simulieren
        raise Exception("Simulierter API-Ausfall: Anthropic-API nicht verfügbar")
    
    # Normaler Aufruf für andere Provider
    return await client.process_query(query, provider, model)

async def run_failover_example():
    client = FailoverMCPClient()
    
    # Ursprüngliche Methode zum Testen mit simuliertem Ausfall überschreiben
    client.process_query_anthropic = lambda query, model: simulate_api_failure(client, query, LLMProvider.ANTHROPIC, model)
    
    try:
        # Mit dem Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py"
        await client.connect_to_server(script_path)
        
        # Anfrage mit Failover verarbeiten
        query = "Erstelle eine Tabelle 'transactions' mit Spalten für id, date, amount und description"
        print(f"\n=== Verarbeite Anfrage mit Failover: {query} ===")
        
        start_time = time.time()
        result = await client.process_query_with_failover(query)
        end_time = time.time()
        
        print(f"\nAnfrage erfolgreich verarbeitet nach {end_time - start_time:.2f}s")
        print(f"Verwendeter Provider: {result['provider']}")
        print(f"Verwendetes Modell: {result['model']}")
        print(f"\nAntwort:\n{result['result'][:200]}...")
        
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_failover_example())
```

Dieses Beispiel:
1. Implementiert ein Failover-System, das mehrere Provider in einer bestimmten Reihenfolge ausprobiert
2. Simuliert einen API-Ausfall für Demo-Zwecke
3. Berichtet über den erfolgreichen Provider und das verwendete Modell

## Beispiel 4: Parallele Verarbeitung mit mehreren LLMs

Der Multi-LLM-Client kann mehrere LLMs parallel nutzen, um Antworten zu vergleichen oder zu kombinieren:

```python
# parallel_processing.py
import asyncio
from multi_llm_mcp_client import MultiLLMMCPClient, LLMProvider

async def run_parallel_processing():
    client = MultiLLMMCPClient()
    
    try:
        # Mit dem Server verbinden
        script_path = "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/filesystem/server.py"
        await client.connect_to_server(script_path)
        
        # Komplexe Anfrage
        query = """
        Bitte analysiere alle Python-Dateien im Verzeichnis '/projects/src'. 
        Identifiziere häufig verwendete Funktionen, bewerte die Codequalität 
        und schlage Verbesserungen vor.
        """
        
        print(f"=== Parallele Anfrageverarbeitung ===")
        print(f"Anfrage: {query}")
        
        # Parallel alle Provider anfragen
        tasks = [
            client.process_query(query, LLMProvider.ANTHROPIC, "claude-3-opus-20240229"),
            client.process_query(query, LLMProvider.OPENAI, "gpt-4o"),
            client.process_query(query, LLMProvider.OLLAMA, "llama3:70b")
        ]
        
        # Warten, bis alle Antworten eingetroffen sind
        responses = await asyncio.gather(*tasks, return_exceptions=True)
        
        # Ergebnisse vergleichen
        print("\n=== Ergebnisvergleich ===")
        
        providers = [LLMProvider.ANTHROPIC, LLMProvider.OPENAI, LLMProvider.OLLAMA]
        
        for i, (provider, response) in enumerate(zip(providers, responses)):
            if isinstance(response, Exception):
                print(f"\n{provider}: Fehler - {str(response)}")
            else:
                print(f"\n{provider}:")
                # Nur eine Zusammenfassung der Antwort anzeigen
                summary = response[:300] + "..." if len(response) > 300 else response
                print(summary)
        
        # Zusammenführen der Erkenntnisse (in einer echten Anwendung würde hier komplexere Logik stehen)
        valid_responses = [r for r in responses if not isinstance(r, Exception)]
        if valid_responses:
            combined_length = sum(len(r) for r in valid_responses)
            print(f"\n=== Zusammengeführte Erkenntnisse ===")
            print(f"Gesamtlänge der Antworten: {combined_length} Zeichen")
            print(f"Anzahl erfolgreicher Antworten: {len(valid_responses)}/{len(providers)}")
        else:
            print("\nKeine gültigen Antworten erhalten.")
            
    finally:
        await client.cleanup()

if __name__ == "__main__":
    asyncio.run(run_parallel_processing())
```

Dieses Beispiel:
1. Sendet dieselbe Anfrage parallel an verschiedene LLM-Provider
2. Sammelt und vergleicht die Antworten
3. Könnte erweitert werden, um die Antworten zu kombinieren oder die beste auszuwählen

Diese Anwendungsbeispiele zeigen die Vielseitigkeit des Multi-LLM-Clients und wie er in verschiedenen Szenarien eingesetzt werden kann, um die Stärken verschiedener LLM-Provider zu nutzen.

Im nächsten Kapitel werden wir praktische Beispiele für den Einsatz des MCP-SDK in realen Anwendungen betrachten.