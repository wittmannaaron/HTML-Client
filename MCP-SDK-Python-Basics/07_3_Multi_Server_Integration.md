# 7.3 Multi-Server-Integration

In diesem Unterkapitel implementieren wir eine Anwendung, die mehrere MCP-Server gleichzeitig nutzt, um komplexere Aufgaben zu bewältigen, die verschiedene Ressourcen erfordern.

## Übersicht

Die Anwendung integriert:
1. Den SQLite-Server für Datenbankspeicherung und -abfragen
2. Den Filesystem-Server für Dokument- und Dateiverwaltung
3. Ein LLM als Orchestrator zwischen den Servern

## Implementierung

```python
# multi_server_integration.py
import os
import asyncio
import json
from contextlib import AsyncExitStack
from dotenv import load_dotenv
from anthropic import AsyncAnthropic
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

class MultiServerIntegration:
    def __init__(self):
        self.anthropic = AsyncAnthropic(api_key=os.environ.get("ANTHROPIC_API_KEY"))
        self.exit_stack = AsyncExitStack()
        self.sqlite_session = None
        self.filesystem_session = None
        self.sqlite_tools = []
        self.filesystem_tools = []
        self.messages = []
    
    async def connect_to_servers(self, sqlite_path, filesystem_path):
        print("Verbinde mit MCP-Servern...")
        
        # Mit SQLite-Server verbinden
        sqlite_params = StdioServerParameters(
            command="python",
            args=[sqlite_path],
        )
        sqlite_read, sqlite_write = await self.exit_stack.enter_async_context(stdio_client(sqlite_params))
        self.sqlite_session = await self.exit_stack.enter_async_context(ClientSession(sqlite_read, sqlite_write))
        await self.sqlite_session.initialize()
        sqlite_tools_result = await self.sqlite_session.list_tools()
        self.sqlite_tools = sqlite_tools_result.tools
        
        print(f"Verbunden mit SQLite-Server: {len(self.sqlite_tools)} Tools verfügbar")
        
        # Mit Filesystem-Server verbinden
        fs_params = StdioServerParameters(
            command="python",
            args=[filesystem_path],
        )
        fs_read, fs_write = await self.exit_stack.enter_async_context(stdio_client(fs_params))
        self.filesystem_session = await self.exit_stack.enter_async_context(ClientSession(fs_read, fs_write))
        await self.filesystem_session.initialize()
        fs_tools_result = await self.filesystem_session.list_tools()
        self.filesystem_tools = fs_tools_result.tools
        
        print(f"Verbunden mit Filesystem-Server: {len(self.filesystem_tools)} Tools verfügbar")
    
    async def setup_environment(self):
        """Grundlegende Umgebung einrichten"""
        # Verzeichnis für Berichte erstellen
        await self.filesystem_session.call_tool(
            "create_directory",
            {"path": "/projects/reports"}
        )
        
        # Datenbanktabelle für Projektdaten erstellen
        await self.sqlite_session.call_tool(
            "create_table",
            {
                "query": """
                CREATE TABLE IF NOT EXISTS projects (
                    id INTEGER PRIMARY KEY,
                    name TEXT NOT NULL,
                    start_date TEXT,
                    end_date TEXT,
                    budget REAL,
                    status TEXT
                )
                """
            }
        )
        
        # Beispielprojetkte hinzufügen
        await self.sqlite_session.call_tool(
            "write_query",
            {
                "query": """
                INSERT OR IGNORE INTO projects (id, name, start_date, end_date, budget, status) VALUES
                    (1, 'Website-Relaunch', '2025-01-15', '2025-04-30', 50000, 'In Bearbeitung'),
                    (2, 'Mobile App', '2025-02-01', '2025-07-31', 120000, 'Geplant'),
                    (3, 'CRM-Integration', '2024-11-01', '2025-03-15', 75000, 'Abgeschlossen')
                """
            }
        )
        
        print("Grundlegende Umgebung eingerichtet")
    
    async def generate_project_report(self, project_id):
        """Generiert einen Projektbericht mit Daten aus der Datenbank"""
        print(f"\nGeneriere Projektbericht für Projekt-ID {project_id}...")
        
        # Projektdaten aus der Datenbank abrufen
        project_data = await self.sqlite_session.call_tool(
            "read_query",
            {"query": f"SELECT * FROM projects WHERE id = {project_id}"}
        )
        
        if not project_data:
            print(f"Projekt mit ID {project_id} nicht gefunden.")
            return
        
        # LLM bitten, einen Bericht zu generieren
        messages = [
            {"role": "user", "content": f"Bitte erstelle einen Projektbericht basierend auf diesen Daten: {json.dumps(project_data)}"}
        ]
        
        response = await self.anthropic.messages.create(
            model="claude-3-opus-20240229",
            max_tokens=1000,
            messages=messages
        )
        
        report_content = response.content[0].text
        
        # Den Bericht in einer Datei speichern
        project_name = project_data[0]["name"].replace(" ", "_").lower()
        report_filename = f"/projects/reports/{project_name}_report.md"
        
        await self.filesystem_session.call_tool(
            "write_file",
            {
                "path": report_filename,
                "content": report_content
            }
        )
        
        print(f"Projektbericht erstellt und gespeichert unter {report_filename}")
        return report_filename
    
    async def update_project_status(self, project_id, new_status):
        """Aktualisiert den Projektstatus in der Datenbank und dokumentiert die Änderung"""
        print(f"\nAktualisiere Status für Projekt-ID {project_id} auf '{new_status}'...")
        
        # Status in der Datenbank aktualisieren
        await self.sqlite_session.call_tool(
            "write_query",
            {"query": f"UPDATE projects SET status = '{new_status}' WHERE id = {project_id}"}
        )
        
        # Statusänderung dokumentieren
        status_log_dir = "/projects/reports/status_logs"
        await self.filesystem_session.call_tool(
            "create_directory",
            {"path": status_log_dir}
        )
        
        # Aktuelles Datum für den Log-Eintrag
        import datetime
        today = datetime.datetime.now().strftime("%Y-%m-%d")
        
        # Projektdaten abrufen
        project_data = await self.sqlite_session.call_tool(
            "read_query",
            {"query": f"SELECT name FROM projects WHERE id = {project_id}"}
        )
        
        project_name = project_data[0]["name"] if project_data else f"Project_{project_id}"
        
        # Log-Datei aktualisieren
        log_file = f"{status_log_dir}/status_changes.txt"
        
        # Prüfen, ob die Log-Datei existiert
        try:
            existing_log = await self.filesystem_session.call_tool(
                "read_file",
                {"path": log_file}
            )
            log_content = existing_log + f"\n{today}: {project_name} - Status geändert zu '{new_status}'"
        except Exception:
            # Datei existiert nicht oder kann nicht gelesen werden
            log_content = f"{today}: {project_name} - Status geändert zu '{new_status}'"
        
        # Log-Datei schreiben
        await self.filesystem_session.call_tool(
            "write_file",
            {
                "path": log_file,
                "content": log_content
            }
        )
        
        print(f"Projektstatus aktualisiert und in Log-Datei dokumentiert")
    
    async def run_integrated_workflow(self):
        """Führt einen integrierten Workflow mit beiden Servern durch"""
        print("\nStarte integrierten Workflow...")
        
        # 1. Projektdaten aus der Datenbank abrufen
        projects = await self.sqlite_session.call_tool(
            "read_query",
            {"query": "SELECT * FROM projects"}
        )
        
        # 2. Für jedes Projekt einen Bericht generieren
        for project in projects:
            report_path = await self.generate_project_report(project["id"])
            
            # 3. Status basierend auf Datum aktualisieren
            import datetime
            today = datetime.datetime.now().date()
            end_date = datetime.datetime.strptime(project["end_date"], "%Y-%m-%d").date()
            
            if end_date < today and project["status"] != "Abgeschlossen":
                await self.update_project_status(project["id"], "Überfällig")
            elif project["status"] == "Geplant" and project["start_date"] <= today.strftime("%Y-%m-%d"):
                await self.update_project_status(project["id"], "In Bearbeitung")
        
        # 4. Zusammenfassenden Bericht erstellen
        summary_list = []
        
        # Aktualisierte Projektdaten abrufen
        updated_projects = await self.sqlite_session.call_tool(
            "read_query",
            {"query": "SELECT * FROM projects"}
        )
        
        # Berichte auflisten
        reports = await self.filesystem_session.call_tool(
            "list_directory",
            {"path": "/projects/reports"}
        )
        report_files = [r for r in reports if "[FILE]" in r and r.endswith(".md")]
        
        # Zusammenfassung mit LLM erstellen
        summary_prompt = f"""
        Bitte erstelle eine kurze Zusammenfassung des Projektstatus basierend auf diesen Daten:
        
        Projekte: {json.dumps(updated_projects)}
        
        Verfügbare Berichte: {report_files}
        """
        
        summary_response = await self.anthropic.messages.create(
            model="claude-3-opus-20240229",
            max_tokens=1000,
            messages=[{"role": "user", "content": summary_prompt}]
        )
        
        summary_content = summary_response.content[0].text
        
        # Zusammenfassung speichern
        summary_file = "/projects/reports/project_summary.md"
        await self.filesystem_session.call_tool(
            "write_file",
            {
                "path": summary_file,
                "content": summary_content
            }
        )
        
        print(f"Integrierten Workflow abgeschlossen. Zusammenfassung gespeichert unter {summary_file}")
    
    async def close(self):
        await self.exit_stack.aclose()
        print("Verbindungen zu MCP-Servern geschlossen")

async def main():
    integration = MultiServerIntegration()
    
    try:
        # Mit Servern verbinden
        await integration.connect_to_servers(
            "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite/server.py",
            "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/filesystem/server.py"
        )
        
        # Grundlegende Umgebung einrichten
        await integration.setup_environment()
        
        # Integrierten Workflow ausführen
        await integration.run_integrated_workflow()
        
    finally:
        await integration.close()

if __name__ == "__main__":
    asyncio.run(main())
```

## Hauptkomponenten

Die Multi-Server-Integration besteht aus folgenden Hauptkomponenten:

1. **Server-Connector**: Verbindet sich mit mehreren MCP-Servern gleichzeitig
2. **Quell-Server**: SQLite für strukturierte Daten (Projektinformationen)
3. **Ziel-Server**: Filesystem für Berichte und Dokumentation
4. **Orchestrator**: LLM für die Generierung von Berichten und intelligente Entscheidungen

## Workflows

Die Anwendung demonstriert folgende integrierte Workflows:

1. **Automatische Berichterstellung**: Generierung von Projektberichten basierend auf Datenbankdaten
2. **Statusüberwachung**: Aktualisierung des Projektstatus basierend auf Zeitplänen
3. **Dokumentation**: Speicherung von Berichten und Logs im Dateisystem
4. **Zusammenfassung**: Erstellung einer Gesamtzusammenfassung aller Projekte

## Vorteile der Multi-Server-Integration

Die Integration mehrerer MCP-Server bietet folgende Vorteile:

- **Spezialisierung**: Jeder Server kann sich auf seine Kernkompetenz konzentrieren
- **Flexibilität**: Server können unabhängig voneinander entwickelt und aktualisiert werden
- **Erweiterbarkeit**: Neue Server können problemlos integriert werden
- **Modularität**: Einzelne Komponenten können ausgetauscht werden, ohne das Gesamtsystem zu beeinträchtigen

Diese Multi-Server-Architektur ermöglicht komplexe Anwendungen, die die Stärken verschiedener Dienste kombinieren und durch LLMs orchestriert werden.