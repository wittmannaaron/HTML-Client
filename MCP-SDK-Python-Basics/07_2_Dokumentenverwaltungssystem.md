# 7.2 Dokumentenverwaltungssystem mit Filesystem-Server

In diesem Unterkapitel erstellen wir ein einfaches Dokumentenverwaltungssystem mit dem Filesystem-Server, das Dokumente indizieren, durchsuchen und zusammenfassen kann.

## Übersicht

Die Anwendung führt folgende Operationen durch:
1. Verbindung zum Filesystem-Server herstellen
2. Dokumente in einem Verzeichnis auflisten und indizieren
3. Inhalte der Dokumente durchsuchen
4. Automatisierte Zusammenfassungen der Dokumente erstellen

## Implementierung

```python
# document_management.py
import os
import asyncio
from dotenv import load_dotenv
from openai import AsyncOpenAI
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

# .env-Datei für API-Schlüssel laden
load_dotenv()

class DocumentManagementSystem:
    def __init__(self):
        self.openai = AsyncOpenAI(api_key=os.environ.get("OPENAI_API_KEY"))
        self.session = None
        self.document_dir = "/projects/documents"  # Pfad im Filesystem-Server
    
    async def connect_to_filesystem_server(self, script_path):
        print("Verbinde mit Filesystem-Server...")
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
        
        print(f"Verbunden mit Filesystem-Server: {len(self.tools)} Tools verfügbar")
    
    async def ensure_document_directory(self):
        """Stellt sicher, dass das Dokumentenverzeichnis existiert"""
        try:
            await self.session.call_tool(
                "create_directory",
                {"path": self.document_dir}
            )
            print(f"Verzeichnis {self.document_dir} bereitgestellt")
        except Exception as e:
            print(f"Hinweis: {str(e)}")
    
    async def create_sample_documents(self):
        """Erstellt einige Beispieldokumente"""
        sample_docs = {
            "project_plan.txt": """
            # Projektplan 2025
            
            ## Ziele
            - Produkteinführung im Q2
            - Umsatzsteigerung um 15%
            - Neue Märkte erschließen
            
            ## Zeitplan
            - Januar-März: Produktentwicklung
            - April-Juni: Markteinführung
            - Juli-September: Expansion
            - Oktober-Dezember: Evaluation
            """,
            
            "financial_report.txt": """
            # Finanzbericht Q1 2025
            
            ## Übersicht
            - Umsatz: 2.3 Millionen €
            - Kosten: 1.8 Millionen €
            - Gewinn: 0.5 Millionen €
            
            ## Details
            Die Umsätze stiegen im Vergleich zum Vorjahr um 12%.
            Hauptwachstumstreiber war der neue Produktbereich.
            """,
            
            "meeting_notes.txt": """
            # Besprechungsnotizen 15.04.2025
            
            ## Teilnehmer
            - Max Mustermann
            - Erika Musterfrau
            - John Doe
            
            ## Themen
            1. Status Update Projekt Alpha
            2. Budget für Q2
            3. Personalbedarf für neue Projekte
            
            ## Entscheidungen
            - Budget für Projekt Alpha wird um 15% erhöht
            - Zwei neue Entwickler werden eingestellt
            - Nächstes Meeting: 29.04.2025
            """
        }
        
        for filename, content in sample_docs.items():
            file_path = f"{self.document_dir}/{filename}"
            await self.session.call_tool(
                "write_file",
                {
                    "path": file_path,
                    "content": content.strip()
                }
            )
            print(f"Dokument {filename} erstellt")
    
    async def index_documents(self):
        """Indiziert alle Dokumente im Verzeichnis"""
        # Verzeichnisinhalt auflisten
        files = await self.session.call_tool(
            "list_directory",
            {"path": self.document_dir}
        )
        
        # Nur Textdateien filtern
        text_files = [f for f in files if "[FILE]" in f and f.endswith(".txt")]
        file_names = [f.split("[FILE] ")[1] for f in text_files]
        
        print(f"Gefundene Dokumente: {', '.join(file_names)}")
        
        # Index erstellen
        index = {}
        for filename in file_names:
            file_path = f"{self.document_dir}/{filename}"
            content = await self.session.call_tool(
                "read_file",
                {"path": file_path}
            )
            
            # Einfacher Index mit Dateiname -> Inhalt
            index[filename] = content
        
        return index
    
    async def summarize_document(self, filename, content):
        """Erstellt eine Zusammenfassung eines Dokuments mit GPT"""
        messages = [
            {"role": "system", "content": "Du bist ein Assistent für Dokumentenzusammenfassungen."},
            {"role": "user", "content": f"Bitte erstelle eine kurze Zusammenfassung (max. 3 Sätze) des folgenden Dokuments:\n\n{content}"}
        ]
        
        response = await self.openai.chat.completions.create(
            model="gpt-4o",
            messages=messages
        )
        
        summary = response.choices[0].message.content
        print(f"\nZusammenfassung von '{filename}':\n{summary}")
        return summary
    
    async def search_documents(self, query):
        """Durchsucht Dokumente nach einem Suchbegriff"""
        index = await self.index_documents()
        
        found = []
        for filename, content in index.items():
            if query.lower() in content.lower():
                found.append(filename)
                
                # Kontext um den Suchbegriff herum extrahieren
                lines = content.split("\n")
                matches = [line for line in lines if query.lower() in line.lower()]
                context = "\n".join(matches[:3])  # Maximal 3 passende Zeilen
                
                print(f"\nTreffer in '{filename}':")
                print(context)
        
        if not found:
            print(f"Keine Dokumente gefunden, die '{query}' enthalten.")
        
        return found
    
    async def close(self):
        if self.session:
            await self.session.close()
            print("Verbindung zum Filesystem-Server geschlossen")

async def main():
    dms = DocumentManagementSystem()
    
    try:
        # Mit Filesystem-Server verbinden
        await dms.connect_to_filesystem_server("/Users/aaron/Projects/mcp-file-server/Projects/servers/src/filesystem/server.py")
        
        # Dokumentenverzeichnis und Beispiele erstellen
        await dms.ensure_document_directory()
        await dms.create_sample_documents()
        
        # Dokumente indizieren
        index = await dms.index_documents()
        
        # Zusammenfassungen erstellen
        for filename, content in index.items():
            await dms.summarize_document(filename, content)
        
        # Dokumente durchsuchen
        search_query = "Budget"
        print(f"\nSuche nach Dokumenten mit '{search_query}':")
        await dms.search_documents(search_query)
        
    finally:
        await dms.close()

if __name__ == "__main__":
    asyncio.run(main())
```

## Hauptfunktionen

Das Dokumentenverwaltungssystem bietet folgende Hauptfunktionen:

1. **Dokumentenerstellung**: Erstellen von Textdokumenten im Dateisystem
2. **Indizierung**: Scannen des Verzeichnisses und Erstellen eines Dokumentenindex
3. **Zusammenfassung**: Automatische Erstellung von Kurzzusammenfassungen mit GPT
4. **Suche**: Durchsuchen von Dokumenten nach Schlüsselwörtern

## Erweiterungsmöglichkeiten

Das Basissystem könnte mit folgenden Funktionen erweitert werden:

- **Metadaten-Extraktion**: Automatisches Erkennen von Autoren, Datumsangaben und Kategorien
- **Volltextindizierung**: Erstellung eines erweiterten Suchindex für schnellere Abfragen
- **Dokumentenklassifikation**: Automatische Kategorisierung nach Themen oder Typen
- **Versionshistorie**: Nachverfolgung von Änderungen an Dokumenten
- **Berechtigungsmanagement**: Zugriffssteuerung für verschiedene Benutzer