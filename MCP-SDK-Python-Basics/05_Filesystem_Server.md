# 5. MCP Filesystem-Server

In diesem Kapitel betrachten wir den MCP Filesystem-Server, der im lokalen Verzeichnis `/Users/aaron/Projects/mcp-file-server/Projects/servers/src/filesystem` vorhanden ist. Dieser Server ermöglicht Datei- und Verzeichnisoperationen über das MCP-Protokoll.

## Überblick über den Filesystem-Server

Der Filesystem MCP-Server ist eine in Node.js implementierte Serveranwendung, die Dateisystemoperationen über das Model Context Protocol (MCP) zur Verfügung stellt. Er ermöglicht LLMs, Dateien zu lesen und zu schreiben, Verzeichnisse zu erstellen und zu durchsuchen, und andere Dateisystemoperationen durchzuführen.

**Wichtig**: Der Server beschränkt Operationen auf die Verzeichnisse, die explizit über die Argumente beim Start angegeben wurden, um die Sicherheit zu gewährleisten.

## API des Filesystem-Servers

### Resources

Der Server stellt eine Resource bereit:

- `file://system`: Eine Schnittstelle für Dateisystemoperationen

### Tools

Der Server bietet eine umfangreiche Sammlung von Tools für Dateisystemoperationen:

#### Datei-Operationen

1. **read_file**
   - Liest den vollständigen Inhalt einer Datei
   - Eingabe: `path` (String)
   - Liest den Dateiinhalt mit UTF-8-Kodierung

2. **read_multiple_files**
   - Liest mehrere Dateien gleichzeitig
   - Eingabe: `paths` (String[])
   - Fehlgeschlagene Lesevorgänge stoppen nicht die gesamte Operation

3. **write_file**
   - Erstellt eine neue Datei oder überschreibt eine vorhandene (mit Vorsicht zu verwenden)
   - Eingaben:
     - `path` (String): Dateipfad
     - `content` (String): Dateiinhalt

4. **edit_file**
   - Führt selektive Bearbeitungen mit erweiterten Musterabgleich- und Formatierungsfunktionen durch
   - Funktionen:
     - Zeilenbasierte und mehrzeilige Inhaltsabgleiche
     - Whitespace-Normalisierung mit Einrückungsbeibehaltung
     - Mehrere gleichzeitige Bearbeitungen mit korrekter Positionierung
     - Erkennung und Beibehaltung von Einrückungsstilen
     - Git-Style Diff-Ausgabe mit Kontext
     - Vorschau von Änderungen mit Dry-Run-Modus
   - Eingaben:
     - `path` (String): Zu bearbeitende Datei
     - `edits` (Array): Liste von Bearbeitungsoperationen
       - `oldText` (String): Zu suchender Text (kann Teilstring sein)
       - `newText` (String): Text, durch den ersetzt werden soll
     - `dryRun` (Boolean): Änderungen vorschauen ohne anzuwenden (Standard: false)
   - Beste Praxis: Immer zuerst `dryRun` verwenden, um Änderungen zu prüfen

#### Verzeichnis-Operationen

5. **create_directory**
   - Erstellt ein neues Verzeichnis oder stellt sicher, dass es existiert
   - Eingabe: `path` (String)
   - Erstellt bei Bedarf übergeordnete Verzeichnisse
   - Erfolgreich ohne Fehler, wenn das Verzeichnis bereits existiert

6. **list_directory**
   - Listet Verzeichnisinhalt mit [FILE] oder [DIR] Präfixen auf
   - Eingabe: `path` (String)

7. **directory_tree**
   - Gibt eine rekursive Baumansicht von Dateien und Verzeichnissen als JSON-Struktur zurück
   - Eingabe: `path` (String)
   - Jeder Eintrag enthält 'name', 'type' (file/directory) und für Verzeichnisse 'children'

8. **move_file**
   - Verschiebt oder benennt Dateien und Verzeichnisse um
   - Eingaben:
     - `source` (String)
     - `destination` (String)
   - Schlägt fehl, wenn das Ziel bereits existiert

#### Such- und Informations-Operationen

9. **search_files**
   - Sucht rekursiv nach Dateien/Verzeichnissen
   - Eingaben:
     - `path` (String): Startverzeichnis
     - `pattern` (String): Suchmuster
     - `excludePatterns` (String[]): Auszuschließende Muster. Glob-Formate werden unterstützt.
   - Groß-/Kleinschreibung wird nicht beachtet
   - Gibt vollständige Pfade zu Übereinstimmungen zurück

10. **get_file_info**
    - Gibt detaillierte Metadaten zu Datei/Verzeichnis zurück
    - Eingabe: `path` (String)
    - Rückgabe:
      - Größe
      - Erstellungszeit
      - Änderungszeit
      - Zugriffszeit
      - Typ (Datei/Verzeichnis)
      - Berechtigungen

11. **list_allowed_directories**
    - Listet alle Verzeichnisse auf, auf die der Server zugreifen darf
    - Keine Eingabe erforderlich
    - Rückgabe:
      - Verzeichnisse, von denen dieser Server lesen/schreiben kann

## Implementierung eines einfachen Python Filesystem-Servers

Da der vorhandene Server in Node.js implementiert ist, zeigen wir hier eine einfache Implementierung in Python mit dem MCP-SDK:

```python
# filesystem_server.py
import os
import shutil
import glob
from datetime import datetime
from mcp.server.fastmcp import FastMCP, Context

# MCP-Server erstellen
mcp = FastMCP("Filesystem")

# Erlaubte Verzeichnisse - für Produktionsumgebungen entsprechend anpassen
ALLOWED_DIRS = [
    os.path.expanduser("~/mcp-test-dir")
]

# Prüfen, ob ein Pfad in den erlaubten Verzeichnissen liegt
def is_path_allowed(path):
    path = os.path.abspath(path)
    for allowed_dir in ALLOWED_DIRS:
        allowed_dir = os.path.abspath(allowed_dir)
        if path == allowed_dir or path.startswith(allowed_dir + os.sep):
            return True
    return False

# Hilfsfunktion zum Überprüfen des Pfads
def validate_path(path):
    if not is_path_allowed(path):
        allowed_dirs_str = ", ".join(ALLOWED_DIRS)
        raise ValueError(f"Zugriff auf Pfad '{path}' nicht erlaubt. Erlaubte Verzeichnisse: {allowed_dirs_str}")
    return path

# Resource für Dateisystemübersicht
@mcp.resource("file://system")
def get_filesystem_info() -> str:
    """Übersicht über das verfügbare Dateisystem"""
    info = "# Filesystem MCP-Server\n\n"
    info += "## Erlaubte Verzeichnisse\n\n"
    
    for directory in ALLOWED_DIRS:
        info += f"- {directory}\n"
        if os.path.exists(directory):
            try:
                dir_size = sum(
                    os.path.getsize(os.path.join(dirpath, filename))
                    for dirpath, _, filenames in os.walk(directory)
                    for filename in filenames
                )
                file_count = sum(len(files) for _, _, files in os.walk(directory))
                dir_count = sum(len(dirs) for _, dirs, _ in os.walk(directory))
                
                info += f"  - Status: Verfügbar\n"
                info += f"  - Größe: {dir_size / (1024*1024):.2f} MB\n"
                info += f"  - Dateien: {file_count}\n"
                info += f"  - Verzeichnisse: {dir_count}\n"
            except Exception as e:
                info += f"  - Status: Fehler beim Abrufen von Informationen: {str(e)}\n"
        else:
            info += f"  - Status: Verzeichnis existiert nicht\n"
    
    return info

# Tool zum Lesen einer Datei
@mcp.tool()
def read_file(path: str) -> str:
    """Liest den vollständigen Inhalt einer Datei"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Datei '{path}' existiert nicht")
    
    if not os.path.isfile(path):
        raise IsADirectoryError(f"'{path}' ist ein Verzeichnis, keine Datei")
    
    with open(path, 'r', encoding='utf-8') as f:
        return f.read()

# Tool zum Lesen mehrerer Dateien
@mcp.tool()
def read_multiple_files(paths: list) -> dict:
    """Liest mehrere Dateien gleichzeitig"""
    results = {}
    errors = {}
    
    for path in paths:
        try:
            path = validate_path(path)
            with open(path, 'r', encoding='utf-8') as f:
                results[path] = f.read()
        except Exception as e:
            errors[path] = str(e)
    
    return {
        "results": results,
        "errors": errors
    }

# Tool zum Schreiben einer Datei
@mcp.tool()
def write_file(path: str, content: str) -> str:
    """Erstellt eine neue Datei oder überschreibt eine vorhandene"""
    path = validate_path(path)
    
    # Verzeichnis erstellen, wenn nötig
    directory = os.path.dirname(path)
    if directory and not os.path.exists(directory):
        os.makedirs(directory)
    
    with open(path, 'w', encoding='utf-8') as f:
        f.write(content)
    
    return f"Datei '{path}' erfolgreich geschrieben"

# Tool zum Bearbeiten einer Datei
@mcp.tool()
def edit_file(path: str, edits: list, dryRun: bool = False) -> str:
    """Bearbeitet Teile einer Datei"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Datei '{path}' existiert nicht")
    
    # Original-Inhalt lesen
    with open(path, 'r', encoding='utf-8') as f:
        content = f.read()
    
    # Kopie für die Änderungen erstellen
    new_content = content
    
    # Änderungen anwenden
    changes = []
    for edit in edits:
        old_text = edit.get('oldText', '')
        new_text = edit.get('newText', '')
        
        if old_text not in new_content:
            changes.append({
                'status': 'error',
                'message': f"Text '{old_text}' wurde nicht in der Datei gefunden"
            })
            continue
        
        # Zählen, wie oft der alte Text vorkommt
        occurrences = new_content.count(old_text)
        if occurrences > 1:
            changes.append({
                'status': 'warning',
                'message': f"Text '{old_text}' kommt {occurrences} Mal vor, ersetze alle Vorkommen"
            })
        
        # Änderung anwenden
        new_content = new_content.replace(old_text, new_text)
        changes.append({
            'status': 'success',
            'oldText': old_text,
            'newText': new_text
        })
    
    # Git-style Diff erstellen
    diff_lines = []
    for i, (old_line, new_line) in enumerate(zip(content.splitlines(), new_content.splitlines())):
        if old_line != new_line:
            diff_lines.append(f"- Zeile {i+1}: {old_line}")
            diff_lines.append(f"+ Zeile {i+1}: {new_line}")
    
    # Zusätzliche Zeilen behandeln
    old_line_count = len(content.splitlines())
    new_line_count = len(new_content.splitlines())
    
    if old_line_count < new_line_count:
        for i in range(old_line_count, new_line_count):
            diff_lines.append(f"+ Zeile {i+1}: {new_content.splitlines()[i]}")
    elif old_line_count > new_line_count:
        for i in range(new_line_count, old_line_count):
            diff_lines.append(f"- Zeile {i+1}: {content.splitlines()[i]}")
    
    # Datei schreiben, wenn kein Dry Run
    if not dryRun and changes and all(change.get('status') != 'error' for change in changes):
        with open(path, 'w', encoding='utf-8') as f:
            f.write(new_content)
    
    # Ergebnis zurückgeben
    result = {
        'dryRun': dryRun,
        'path': path,
        'changes': changes,
        'diff': diff_lines
    }
    
    return result

# Tool zum Erstellen eines Verzeichnisses
@mcp.tool()
def create_directory(path: str) -> str:
    """Erstellt ein neues Verzeichnis oder stellt sicher, dass es existiert"""
    path = validate_path(path)
    
    if os.path.exists(path):
        if os.path.isdir(path):
            return f"Verzeichnis '{path}' existiert bereits"
        else:
            raise FileExistsError(f"'{path}' existiert bereits als Datei")
    
    os.makedirs(path)
    return f"Verzeichnis '{path}' erfolgreich erstellt"

# Tool zum Auflisten eines Verzeichnisses
@mcp.tool()
def list_directory(path: str) -> list:
    """Listet den Inhalt eines Verzeichnisses auf"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Pfad '{path}' existiert nicht")
    
    if not os.path.isdir(path):
        raise NotADirectoryError(f"'{path}' ist keine Verzeichnis")
    
    entries = []
    for entry in os.listdir(path):
        entry_path = os.path.join(path, entry)
        prefix = "[DIR]" if os.path.isdir(entry_path) else "[FILE]"
        entries.append(f"{prefix} {entry}")
    
    return entries

# Tool zum Erstellen einer Verzeichnisstruktur
@mcp.tool()
def directory_tree(path: str) -> dict:
    """Gibt eine rekursive Baumansicht von Dateien und Verzeichnissen zurück"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Pfad '{path}' existiert nicht")
    
    if not os.path.isdir(path):
        raise NotADirectoryError(f"'{path}' ist kein Verzeichnis")
    
    def build_tree(dir_path):
        name = os.path.basename(dir_path)
        if os.path.isfile(dir_path):
            return {"name": name, "type": "file"}
        
        result = {"name": name, "type": "directory", "children": []}
        
        try:
            entries = os.listdir(dir_path)
            for entry in entries:
                entry_path = os.path.join(dir_path, entry)
                result["children"].append(build_tree(entry_path))
        except PermissionError:
            result["children"].append({"name": "Zugriff verweigert", "type": "error"})
        
        return result
    
    return build_tree(path)

# Tool zum Verschieben/Umbenennen einer Datei oder eines Verzeichnisses
@mcp.tool()
def move_file(source: str, destination: str) -> str:
    """Verschiebt oder benennt Dateien und Verzeichnisse um"""
    source = validate_path(source)
    destination = validate_path(destination)
    
    if not os.path.exists(source):
        raise FileNotFoundError(f"Quelle '{source}' existiert nicht")
    
    if os.path.exists(destination):
        raise FileExistsError(f"Ziel '{destination}' existiert bereits")
    
    # Verzeichnis für das Ziel erstellen, wenn nötig
    dest_dir = os.path.dirname(destination)
    if dest_dir and not os.path.exists(dest_dir):
        os.makedirs(dest_dir)
    
    shutil.move(source, destination)
    return f"'{source}' erfolgreich nach '{destination}' verschoben"

# Tool zum Suchen von Dateien
@mcp.tool()
def search_files(path: str, pattern: str, excludePatterns: list = None) -> list:
    """Sucht rekursiv nach Dateien/Verzeichnissen"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Pfad '{path}' existiert nicht")
    
    if not os.path.isdir(path):
        raise NotADirectoryError(f"'{path}' ist kein Verzeichnis")
    
    if excludePatterns is None:
        excludePatterns = []
    
    matches = []
    
    for root, dirs, files in os.walk(path):
        # Verzeichnisse ausschließen
        dirs_to_remove = []
        for exclude in excludePatterns:
            dirs_to_remove.extend([d for d in dirs if glob.fnmatch.fnmatch(d.lower(), exclude.lower())])
        for d in dirs_to_remove:
            if d in dirs:
                dirs.remove(d)
        
        # Übereinstimmende Dateien hinzufügen
        for filename in files:
            if glob.fnmatch.fnmatch(filename.lower(), pattern.lower()):
                # Dateien ausschließen
                if not any(glob.fnmatch.fnmatch(filename.lower(), exclude.lower()) for exclude in excludePatterns):
                    matches.append(os.path.join(root, filename))
    
    return matches

# Tool zum Abrufen von Datei-Informationen
@mcp.tool()
def get_file_info(path: str) -> dict:
    """Gibt detaillierte Metadaten zu Datei/Verzeichnis zurück"""
    path = validate_path(path)
    
    if not os.path.exists(path):
        raise FileNotFoundError(f"Pfad '{path}' existiert nicht")
    
    stat_info = os.stat(path)
    
    return {
        "path": path,
        "size": stat_info.st_size,
        "type": "directory" if os.path.isdir(path) else "file",
        "created": datetime.fromtimestamp(stat_info.st_ctime).isoformat(),
        "modified": datetime.fromtimestamp(stat_info.st_mtime).isoformat(),
        "accessed": datetime.fromtimestamp(stat_info.st_atime).isoformat(),
        "permissions": oct(stat_info.st_mode)[-3:],  # Berechtigungen im Oktalformat
    }

# Tool zum Auflisten erlaubter Verzeichnisse
@mcp.tool()
def list_allowed_directories() -> list:
    """Listet alle Verzeichnisse auf, auf die der Server zugreifen darf"""
    return ALLOWED_DIRS

# Server ausführen
if __name__ == "__main__":
    # Verzeichnis für Tests erstellen, wenn es nicht existiert
    test_dir = os.path.expanduser("~/mcp-test-dir")
    if not os.path.exists(test_dir):
        os.makedirs(test_dir)
    
    # MCP-Server starten
    mcp.run()
```

## Verwendung mit Claude Desktop

Sie können den Filesystem-Server mit Claude Desktop verwenden, indem Sie ihn in Ihrer `claude_desktop_config.json` konfigurieren:

### Mit Docker

```json
"mcpServers": {
  "filesystem": {
    "command": "docker",
    "args": [
      "run",
      "-i",
      "--rm",
      "--mount", "type=bind,src=/Users/username/Desktop,dst=/projects/Desktop",
      "--mount", "type=bind,src=/path/to/other/allowed/dir,dst=/projects/other/allowed/dir,ro",
      "--mount", "type=bind,src=/path/to/file.txt,dst=/projects/path/to/file.txt",
      "mcp/filesystem",
      "/projects"
    ]
  }
}
```

### Mit NPX

```json
"mcpServers": {
  "filesystem": {
    "command": "npx",
    "args": [
      "-y",
      "@modelcontextprotocol/server-filesystem",
      "/Users/username/Desktop",
      "/path/to/other/allowed/dir"
    ]
  }
}
```

## Beispiele für die Verwendung in einem Client

Hier sind einige Beispiele, wie Sie den Filesystem-Server in einem MCP-Client verwenden können:

### Dateien lesen

```python
# Eine einzelne Datei lesen
file_content = await session.call_tool(
    "read_file",
    {
        "path": "/projects/Desktop/example.txt"
    }
)
print(file_content)

# Mehrere Dateien gleichzeitig lesen
multiple_files = await session.call_tool(
    "read_multiple_files",
    {
        "paths": [
            "/projects/Desktop/example1.txt",
            "/projects/Desktop/example2.txt"
        ]
    }
)
print(multiple_files["results"])
if multiple_files["errors"]:
    print("Fehler beim Lesen einiger Dateien:", multiple_files["errors"])
```

### Dateien schreiben und bearbeiten

```python
# Eine neue Datei erstellen
write_result = await session.call_tool(
    "write_file",
    {
        "path": "/projects/Desktop/new_file.txt",
        "content": "Dies ist der Inhalt der neuen Datei.\nMit mehreren Zeilen."
    }
)
print(write_result)

# Eine bestehende Datei bearbeiten (zuerst mit dry run)
edit_preview = await session.call_tool(
    "edit_file",
    {
        "path": "/projects/Desktop/new_file.txt",
        "edits": [
            {
                "oldText": "Dies ist der Inhalt",
                "newText": "Das ist der aktualisierte Inhalt"
            }
        ],
        "dryRun": True
    }
)
print("Vorschau der Änderungen:")
print(edit_preview["diff"])

# Wenn die Vorschau gut aussieht, die Änderungen anwenden
edit_result = await session.call_tool(
    "edit_file",
    {
        "path": "/projects/Desktop/new_file.txt",
        "edits": [
            {
                "oldText": "Dies ist der Inhalt",
                "newText": "Das ist der aktualisierte Inhalt"
            }
        ],
        "dryRun": False
    }
)
print("Änderungen angewendet:", edit_result["changes"])
```

### Verzeichnisse verwalten

```python
# Ein neues Verzeichnis erstellen
mkdir_result = await session.call_tool(
    "create_directory",
    {
        "path": "/projects/Desktop/new_directory"
    }
)
print(mkdir_result)

# Inhalt eines Verzeichnisses auflisten
dir_contents = await session.call_tool(
    "list_directory",
    {
        "path": "/projects/Desktop"
    }
)
print("Verzeichnisinhalt:")
for item in dir_contents:
    print(f"- {item}")

# Eine Datei verschieben
move_result = await session.call_tool(
    "move_file",
    {
        "source": "/projects/Desktop/new_file.txt",
        "destination": "/projects/Desktop/new_directory/moved_file.txt"
    }
)
print(move_result)
```

### Suchen und Informationen abrufen

```python
# Nach Dateien suchen
search_results = await session.call_tool(
    "search_files",
    {
        "path": "/projects/Desktop",
        "pattern": "*.txt",
        "excludePatterns": ["*temp*", "*.bak"]
    }
)
print("Gefundene Dateien:")
for file in search_results:
    print(f"- {file}")

# Informationen über eine Datei abrufen
file_info = await session.call_tool(
    "get_file_info",
    {
        "path": "/projects/Desktop/new_directory/moved_file.txt"
    }
)
print("Datei-Informationen:")
print(f"- Typ: {file_info['type']}")
print(f"- Größe: {file_info['size']} Bytes")
print(f"- Erstellt: {file_info['created']}")
print(f"- Zuletzt geändert: {file_info['modified']}")
```

## Anwendungsfälle

Der Filesystem MCP-Server eignet sich gut für folgende Anwendungsfälle:

1. **Dokumentenverwaltung**: LLMs können Dokumentbibliotheken durchsuchen, Inhalte abrufen und neue Dokumente erstellen.

2. **Code-Unterstützung**: Bei der Softwareentwicklung kann der Server Codedateien lesen, bearbeiten und erstellen.

3. **Datenanalyse**: Zugriff auf lokale Daten für Analyse und Verarbeitung durch das LLM.

4. **Inhaltserstellung**: Generierung und Speicherung von Inhalten wie Artikeln, Berichten oder Präsentationen.

5. **Projektmanagement**: Verwaltung von Projektstrukturen, Aufgabenlisten und Dokumentation.

Im nächsten Kapitel werden wir uns mit der Integration des MCP-SDK mit verschiedenen LLM-SDKs (OpenAI, Anthropic und Ollama) befassen.