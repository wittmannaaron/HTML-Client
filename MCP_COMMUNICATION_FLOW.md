# MCP Communication Flow Diagram

## 🔄 Expected vs Current Communication Flow

### ✅ Expected MCP Communication Flow

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   JavaScript    │    │   Swift MCP     │    │   MCP Server    │
│   (WebView)     │    │     Client      │    │   (Process)     │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         │                       │                       │
         │ 1. App Startup        │                       │
         │──────────────────────▶│                       │
         │                       │ 2. Start Process      │
         │                       │──────────────────────▶│
         │                       │                       │
         │                       │ 3. Initialize Request │
         │                       │──────────────────────▶│
         │                       │   {"jsonrpc":"2.0",   │
         │                       │    "method":"init",   │
         │                       │    "params":{...}}    │
         │                       │                       │
         │                       │ 4. Initialize Response│
         │                       │◀──────────────────────│
         │                       │   {"jsonrpc":"2.0",   │
         │                       │    "result":{...}}    │
         │                       │                       │
         │                       │ 5. Initialized Notify │
         │                       │──────────────────────▶│
         │                       │   {"jsonrpc":"2.0",   │
         │                       │    "method":"init'd"} │
         │                       │                       │
         │                       │ 6. List Tools Request │
         │                       │──────────────────────▶│
         │                       │   {"method":"tools/   │
         │                       │    list"}             │
         │                       │                       │
         │                       │ 7. Tools Response     │
         │                       │◀──────────────────────│
         │                       │   {"result":{"tools": │
         │                       │    [...]}}            │
         │                       │                       │
         │                       │ 8. Resources Request  │
         │                       │──────────────────────▶│
         │                       │                       │
         │                       │ 9. Resources Response │
         │                       │◀──────────────────────│
         │                       │                       │
         │ 10. User Message      │                       │
         │──────────────────────▶│                       │
         │                       │                       │
         │                       │ 11. Tool Call Request │
         │                       │──────────────────────▶│
         │                       │                       │
         │                       │ 12. Tool Result       │
         │                       │◀──────────────────────│
         │                       │                       │
         │ 13. Response          │                       │
         │◀──────────────────────│                       │
```

### ❌ Current Broken Communication Flow

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   JavaScript    │    │   Swift MCP     │    │   MCP Server    │
│   (WebView)     │    │     Client      │    │   (Process)     │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         │                       │                       │
         │ 1. App Startup        │                       │
         │──────────────────────▶│                       │
         │                       │ 2. Start Process      │
         │                       │──────────────────────▶│
         │                       │                       │
         │                       │ 3. Initialize Request │
         │                       │──────────────────────▶│
         │                       │   ❌ Missing "jsonrpc" │
         │                       │   ❌ Wrong structure   │
         │                       │                       │
         │                       │ 4. ❌ No Response/Error│
         │                       │◀──────────────────────│
         │                       │                       │
         │                       │ ❌ STOPS HERE         │
         │                       │   No "initialized"    │
         │                       │   No tool discovery   │
         │                       │                       │
         │ 10. User Message      │                       │
         │──────────────────────▶│                       │
         │                       │                       │
         │                       │ ❌ No tools available │
         │                       │                       │
         │ 13. ❌ Fallback Only  │                       │
         │◀──────────────────────│                       │
         │   (Direct Ollama)     │                       │
```

## 🔧 Key Protocol Elements

### Message Types

#### 1. Request Messages
```json
{
  "jsonrpc": "2.0",
  "id": "unique-id",
  "method": "method_name",
  "params": { ... }
}
```

#### 2. Response Messages  
```json
{
  "jsonrpc": "2.0",
  "id": "unique-id",
  "result": { ... }
}
```

#### 3. Error Responses
```json
{
  "jsonrpc": "2.0", 
  "id": "unique-id",
  "error": {
    "code": -1,
    "message": "Error description"
  }
}
```

#### 4. Notifications (no response expected)
```json
{
  "jsonrpc": "2.0",
  "method": "notification_name",
  "params": { ... }
}
```

## 🚨 Critical Protocol Requirements

### Required Handshake Sequence
1. **Client** → **Server**: `initialize` request
2. **Server** → **Client**: `initialize` response  
3. **Client** → **Server**: `initialized` notification
4. **Client** → **Server**: `tools/list` request
5. **Server** → **Client**: `tools/list` response
6. **Client** → **Server**: `resources/list` request
7. **Server** → **Client**: `resources/list` response

### Message Transport  
- **Protocol**: JSON-RPC 2.0 over stdio
- **Format**: One JSON message per line
- **Encoding**: UTF-8
- **Termination**: Each message ends with `\n`

### Process Communication
```
Swift Process ──stdin──▶ MCP Server Process
             ◀─stdout── 
             ◀─stderr── (for errors/logs)
```

## 🔍 Debugging Points

### 1. Process Level
- ✅ Process starts with correct command/args
- ✅ Pipes connected (stdin/stdout/stderr)
- ✅ Process remains alive

### 2. Message Level  
- ❌ Messages include `jsonrpc: "2.0"`
- ❌ Messages properly formatted as JSON-RPC
- ❌ Messages terminated with newline

### 3. Protocol Level
- ❌ Complete handshake sequence
- ❌ Tool/resource discovery
- ❌ Response correlation by ID
- ❌ Error handling

### 4. Integration Level
- ✅ Swift-JavaScript bridge
- ❌ MCP response delivery to WebView
- ✅ Fallback to direct Ollama

## 🎯 Success Indicators

### Console Output Should Show:
```
🔧 Loaded 6 MCP servers from config
🚀 Connecting to MCP server: filesystem
📡 SEND: {"jsonrpc":"2.0","id":"xyz","method":"initialize",...}
📡 RECV: {"jsonrpc":"2.0","id":"xyz","result":{...}}
📡 SEND: {"jsonrpc":"2.0","method":"initialized"}
📡 SEND: {"jsonrpc":"2.0","id":"abc","method":"tools/list"}
📡 RECV: {"jsonrpc":"2.0","id":"abc","result":{"tools":[...]}}
✅ Connected to MCP server: filesystem (5 tools available)
```

### Settings Window Should Show:
- All servers status: "Connected" 
- Tool count for each server
- Green status indicators

### Chat Should Work:
- MCP-enhanced responses when tools are relevant
- Fallback to direct Ollama when MCP not applicable
- No "No MCP response received" errors

## 📚 Protocol References

- **MCP Specification**: https://spec.modelcontextprotocol.io/
- **JSON-RPC 2.0**: https://www.jsonrpc.org/specification  
- **Working Examples**: `MCP-SDK-Python-Basics/03_MCP_Client_erstellen.md`