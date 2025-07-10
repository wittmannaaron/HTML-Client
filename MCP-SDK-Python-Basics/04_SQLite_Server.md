# 4. MCP SQLite-Server

In diesem Kapitel werden wir uns mit dem MCP SQLite-Server beschäftigen, der im lokalen Verzeichnis `/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite` vorhanden ist. Wir werden die Funktionen und Verwendung dieses Servers im Detail untersuchen.

## Überblick über den SQLite-Server

Der SQLite MCP-Server ist eine Implementierung des Model Context Protocol, die Datenbank-Interaktionen und Business-Intelligence-Funktionen über SQLite bereitstellt. Mit diesem Server können SQL-Abfragen ausgeführt, Geschäftsdaten analysiert und automatisch Business-Insight-Memos generiert werden.

## Komponenten des SQLite-Servers

### Resources

Der Server stellt eine einzige dynamische Resource bereit:

- `memo://insights`: Ein kontinuierlich aktualisiertes Memo mit Geschäftserkenntnissen, das während der Analyse entdeckte Erkenntnisse sammelt
  - Wird automatisch aktualisiert, wenn neue Erkenntnisse über das Tool `append_insight` hinzugefügt werden

### Prompts

Der Server bietet einen Demonstrations-Prompt:

- `mcp-demo`: Interaktiver Prompt, der Benutzer durch Datenbankoperationen führt
  - Benötigt das Argument `topic`: Die Geschäftsdomäne, die analysiert werden soll
  - Generiert passende Datenbank-Schemas und Beispieldaten
  - Führt Benutzer durch Analyse und Erkenntnisgenerierung
  - Integriert sich mit dem Business-Insights-Memo

### Tools

Der Server bietet sechs Kern-Tools:

#### Abfrage-Tools

1. `read_query`
   - Führt SELECT-Abfragen aus, um Daten aus der Datenbank zu lesen
   - Eingabe:
     - `query` (String): Die SELECT-SQL-Abfrage
   - Rückgabe: Abfrageergebnisse als Array von Objekten

2. `write_query`
   - Führt INSERT-, UPDATE- oder DELETE-Abfragen aus
   - Eingabe:
     - `query` (String): Die SQL-Modifikationsabfrage
   - Rückgabe: `{ affected_rows: number }`

3. `create_table`
   - Erstellt neue Tabellen in der Datenbank
   - Eingabe:
     - `query` (String): CREATE TABLE SQL-Statement
   - Rückgabe: Bestätigung der Tabellenerstellung

#### Schema-Tools

4. `list_tables`
   - Liefert eine Liste aller Tabellen in der Datenbank
   - Keine Eingabe erforderlich
   - Rückgabe: Array von Tabellennamen

5. `describe_table`
   - Zeigt Schema-Informationen für eine bestimmte Tabelle
   - Eingabe:
     - `table_name` (String): Name der zu beschreibenden Tabelle
   - Rückgabe: Array von Spaltendefinitionen mit Namen und Typen

#### Analyse-Tools

6. `append_insight`
   - Fügt neue Geschäftserkenntnisse zum Memo-Resource hinzu
   - Eingabe:
     - `insight` (String): Geschäftserkenntnis aus der Datenanalyse
   - Rückgabe: Bestätigung der Erkenntnis-Hinzufügung
   - Löst Update der Resource `memo://insights` aus

## Implementierung eines einfachen SQLite-Servers

Hier ist eine einfache Implementierung eines SQLite-Servers mit Python und dem MCP-SDK:

```python
# sqlite_server.py
import sqlite3
from mcp.server.fastmcp import FastMCP, Context

# MCP-Server erstellen
mcp = FastMCP("SQLite-Datenbank")

# In-Memory-Datenbank verwenden (für Produktionsumgebungen eine echte DB-Datei verwenden)
DB_PATH = ":memory:"

# Hilfsfunktion zum Verbinden mit der Datenbank
def get_connection():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row  # Ergebnisse als Dict zurückgeben
    return conn

# Hilfsfunktion zum Konvertieren von Abfrageergebnissen in JSON-serialisierbare Form
def result_to_dict(cursor):
    columns = [col[0] for col in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]

# Resource für den aktuellen Datenbank-Status
@mcp.resource("sqlite://status")
def get_db_status() -> str:
    """Informationen über den aktuellen Datenbankstatus"""
    conn = get_connection()
    cursor = conn.cursor()
    
    # Tabellen zählen
    tables = cursor.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()
    table_count = len(tables)
    
    # Datensätze in jeder Tabelle zählen
    table_stats = []
    for table in tables:
        table_name = table[0]
        count = cursor.execute(f"SELECT COUNT(*) FROM {table_name}").fetchone()[0]
        table_stats.append(f"- {table_name}: {count} Einträge")
    
    conn.close()
    
    return f"""
    Datenbankstatus:
    - Datenbankpfad: {DB_PATH}
    - Anzahl Tabellen: {table_count}
    
    Tabellen:
    {chr(10).join(table_stats) if table_stats else "Keine Tabellen vorhanden"}
    """

# Tool zum Lesen von Daten
@mcp.tool()
def read_query(query: str) -> list:
    """SELECT-Abfrage ausführen, um Daten aus der Datenbank zu lesen"""
    if not query.strip().lower().startswith("select"):
        raise ValueError("Nur SELECT-Abfragen sind erlaubt")
    
    conn = get_connection()
    cursor = conn.cursor()
    cursor.execute(query)
    
    results = result_to_dict(cursor)
    conn.close()
    
    return results

# Tool zum Schreiben von Daten
@mcp.tool()
def write_query(query: str) -> dict:
    """INSERT-, UPDATE- oder DELETE-Abfrage ausführen"""
    query_lower = query.strip().lower()
    if query_lower.startswith("select") or query_lower.startswith("pragma"):
        raise ValueError("Nur Schreiboperationen (INSERT, UPDATE, DELETE) sind erlaubt")
    
    conn = get_connection()
    cursor = conn.cursor()
    cursor.execute(query)
    affected_rows = cursor.rowcount
    
    conn.commit()
    conn.close()
    
    return {"affected_rows": affected_rows}

# Tool zum Erstellen von Tabellen
@mcp.tool()
def create_table(query: str) -> str:
    """Neue Tabelle in der Datenbank erstellen"""
    if not query.strip().lower().startswith("create table"):
        raise ValueError("Nur CREATE TABLE-Statements sind erlaubt")
    
    conn = get_connection()
    cursor = conn.cursor()
    cursor.execute(query)
    
    conn.commit()
    conn.close()
    
    # Tabellenname aus der Abfrage extrahieren
    table_name = query.split("create table", 1)[1].strip().split("(")[0].strip()
    
    return f"Tabelle '{table_name}' erfolgreich erstellt"

# Tool zum Auflisten aller Tabellen
@mcp.tool()
def list_tables() -> list:
    """Liste aller Tabellen in der Datenbank abrufen"""
    conn = get_connection()
    cursor = conn.cursor()
    
    cursor.execute("SELECT name FROM sqlite_master WHERE type='table'")
    tables = [row[0] for row in cursor.fetchall()]
    
    conn.close()
    
    return tables

# Tool zum Beschreiben einer Tabelle
@mcp.tool()
def describe_table(table_name: str) -> list:
    """Schema-Informationen für eine bestimmte Tabelle anzeigen"""
    conn = get_connection()
    cursor = conn.cursor()
    
    # Überprüfen, ob die Tabelle existiert
    cursor.execute("SELECT name FROM sqlite_master WHERE type='table' AND name=?", (table_name,))
    if not cursor.fetchone():
        conn.close()
        raise ValueError(f"Tabelle '{table_name}' existiert nicht")
    
    # Spaltendefinitionen abrufen
    cursor.execute(f"PRAGMA table_info({table_name})")
    columns = [
        {
            "name": col["name"],
            "type": col["type"],
            "notnull": bool(col["notnull"]),
            "pk": bool(col["pk"]),
            "default": col["dflt_value"]
        }
        for col in cursor.fetchall()
    ]
    
    conn.close()
    
    return columns

# Variable für das Business-Insights-Memo
business_insights = []

# Resource für das Business-Insights-Memo
@mcp.resource("memo://insights")
def get_insights_memo() -> str:
    """Das aktuelle Business-Insights-Memo abrufen"""
    if not business_insights:
        return "Noch keine Erkenntnisse hinzugefügt."
    
    memo = "# Business Insights Memo\n\n"
    for i, insight in enumerate(business_insights, 1):
        memo += f"## Erkenntnis {i}\n\n{insight}\n\n"
    
    return memo

# Tool zum Hinzufügen von Erkenntnissen
@mcp.tool()
def append_insight(insight: str) -> str:
    """Neue Geschäftserkenntnis zum Memo hinzufügen"""
    business_insights.append(insight)
    return f"Erkenntnis #{len(business_insights)} hinzugefügt"

# Server ausführen
if __name__ == "__main__":
    # Beispieltabelle erstellen
    connection = get_connection()
    connection.execute("""
    CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT UNIQUE,
        age INTEGER
    )
    """)
    
    # Beispieldaten einfügen
    connection.execute("""
    INSERT OR IGNORE INTO users (id, name, email, age) VALUES
        (1, 'Max Mustermann', 'max@example.com', 32),
        (2, 'Erika Musterfrau', 'erika@example.com', 28),
        (3, 'John Doe', 'john@example.com', 45)
    """)
    
    connection.commit()
    connection.close()
    
    # MCP-Server starten
    mcp.run()
```

## Verwendung mit Claude Desktop

Sie können den SQLite-Server mit Claude Desktop verwenden, indem Sie ihn in Ihrer `claude_desktop_config.json` konfigurieren:

### Mit uv

```json
"mcpServers": {
  "sqlite": {
    "command": "uv",
    "args": [
      "--directory",
      "/Users/aaron/Projects/mcp-file-server/Projects/servers/src/sqlite",
      "run",
      "mcp-server-sqlite",
      "--db-path",
      "~/test.db"
    ]
  }
}
```

### Mit Docker

```json
"mcpServers": {
  "sqlite": {
    "command": "docker",
    "args": [
      "run",
      "--rm",
      "-i",
      "-v",
      "mcp-test:/mcp",
      "mcp/sqlite",
      "--db-path",
      "/mcp/test.db"
    ]
  }
}
```

## Beispiele für die Verwendung in einem Client

Hier sind einige Beispiele, wie Sie den SQLite-Server in einem MCP-Client verwenden können:

### Tabelle erstellen und Daten einfügen

```python
# Tabelle erstellen
table_create_result = await session.call_tool(
    "create_table",
    {
        "query": """
        CREATE TABLE products (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            price REAL NOT NULL,
            stock INTEGER DEFAULT 0
        )
        """
    }
)
print(table_create_result)

# Daten einfügen
insert_result = await session.call_tool(
    "write_query",
    {
        "query": """
        INSERT INTO products (name, price, stock) VALUES
        ('Laptop', 999.99, 25),
        ('Smartphone', 699.99, 50),
        ('Headphones', 129.99, 100)
        """
    }
)
print(insert_result)  # {'affected_rows': 3}
```

### Daten abfragen

```python
# Alle Produkte abrufen
products_result = await session.call_tool(
    "read_query",
    {
        "query": "SELECT * FROM products"
    }
)
print(products_result)  # [{'id': 1, 'name': 'Laptop', 'price': 999.99, 'stock': 25}, ...]

# Produkte mit niedrigem Lagerbestand finden
low_stock_result = await session.call_tool(
    "read_query",
    {
        "query": "SELECT * FROM products WHERE stock < 30"
    }
)
print(low_stock_result)  # [{'id': 1, 'name': 'Laptop', 'price': 999.99, 'stock': 25}]
```

### Erkenntnis hinzufügen

```python
# Eine Geschäftserkenntnis hinzufügen
insight_result = await session.call_tool(
    "append_insight",
    {
        "insight": "Laptop-Produkte haben den höchsten Wert pro Einheit, aber einen relativ niedrigen Lagerbestand. Es könnte sinnvoll sein, die Bestellmenge zu erhöhen, um potenzielle Verkaufschancen nicht zu verpassen."
    }
)
print(insight_result)  # Erkenntnis #1 hinzugefügt

# Das Insights-Memo abrufen
insights_memo, _ = await session.read_resource("memo://insights")
print(insights_memo)
```

## Anwendungsfälle

Der SQLite MCP-Server eignet sich gut für folgende Anwendungsfälle:

1. **Datenanalyse und -exploration**: LLMs können komplexe Datenanalysen durchführen, indem sie SQL-Abfragen ausführen und die Ergebnisse interpretieren.

2. **Business Intelligence**: Der Server kann als Werkzeug zur Entdeckung von Geschäftserkenntnissen dienen, indem er Daten analysiert und wichtige Erkenntnisse in einem Memo sammelt.

3. **Prototyping und Entwicklung**: Entwickler können schnell Datenbankstrukturen erstellen und testen, ohne eine vollständige Datenbank-Infrastruktur aufbauen zu müssen.

4. **Lehr- und Lernzwecke**: Der Server kann als Lernwerkzeug für SQL und Datenbankkonzepte dienen, indem er eine einfache und interaktive Umgebung bietet.

Im nächsten Kapitel werden wir den MCP Filesystem-Server untersuchen, der Operationen auf dem Dateisystem ermöglicht.