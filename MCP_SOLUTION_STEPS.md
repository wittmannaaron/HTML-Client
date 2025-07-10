# MCP Client-Server Communication Fix - Step-by-Step Instructions

## 🎯 Overview
Fix the MCP client-server communication in OllamaChat by implementing proper JSON-RPC protocol compliance and complete handshake sequence.

## 📝 Prerequisites
- Working OllamaChat app (v0.8rc5)
- MCP servers configured in `claude_desktop_config.json`
- Development environment set up

## 🔧 Step 1: Fix MCPMessage Structure

### Problem
`OllamaChat.swift:1230-1250` - MCPMessage missing required `jsonrpc` field

### Solution
Update MCPMessage struct to include required JSON-RPC fields:

```swift
// In OllamaChat.swift, find struct MCPMessage and replace with:
struct MCPMessage: Codable {
    let jsonrpc: String = "2.0"  // Required for JSON-RPC 2.0
    let id: String?              // Null for notifications
    let method: String?          // Method name for requests/notifications
    let params: MCPParams?       // Parameters (optional)
    let result: [String: Any]?   // Result for responses
    let error: MCPError?         // Error for error responses
    
    // Custom initializers for different message types
    init(id: String, method: String, params: MCPParams? = nil) {
        self.id = id
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }
    
    // For notifications (no id)
    init(method: String, params: MCPParams? = nil) {
        self.id = nil
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }
    
    // For responses
    init(id: String, result: [String: Any]) {
        self.id = id
        self.method = nil
        self.params = nil
        self.result = result
        self.error = nil
    }
}
```

## 🔧 Step 2: Implement Complete MCP Handshake

### Problem
`OllamaChat.swift:1287-1300` - Only sends `initialize`, missing `initialized` notification

### Solution
Replace the `initialize()` function with complete handshake:

```swift
private func initialize() async throws {
    // Step 1: Send initialize request
    var params = MCPParams()
    params.protocolVersion = "2024-11-05"
    params.capabilities = MCPCapabilities()
    params.clientInfo = MCPClientInfo(name: "OllamaChat", version: "0.8.0")
    
    let initMessage = MCPMessage(
        id: UUID().uuidString,
        method: "initialize",
        params: params
    )
    
    // Send and wait for response
    let response = try await sendMessage(initMessage)
    
    // Step 2: Send initialized notification (no response expected)
    let initializedNotification = MCPMessage(method: "initialized")
    try await sendNotification(initializedNotification)
    
    // Step 3: Discover available tools and resources
    try await discoverCapabilities()
}

private func sendNotification(_ message: MCPMessage) async throws {
    guard let inputPipe = inputPipe, isConnected else {
        throw MCPError.serverError
    }
    
    let encoder = JSONEncoder()
    let messageData = try encoder.encode(message)
    var dataWithNewline = messageData
    dataWithNewline.append("\n".data(using: .utf8)!)
    
    inputPipe.fileHandleForWriting.write(dataWithNewline)
    // Notifications don't expect responses
}

private func discoverCapabilities() async throws {
    // List available tools
    let toolsRequest = MCPMessage(
        id: UUID().uuidString,
        method: "tools/list"
    )
    let toolsResponse = try await sendMessage(toolsRequest)
    // Process tools response...
    
    // List available resources  
    let resourcesRequest = MCPMessage(
        id: UUID().uuidString,
        method: "resources/list"
    )
    let resourcesResponse = try await sendMessage(resourcesRequest)
    // Process resources response...
}
```

## 🔧 Step 3: Fix Message Parsing and Response Handling

### Problem
`OllamaChat.swift:1104-1150` - startReading() may not handle all response types

### Solution
Enhance message parsing to handle responses, notifications, and errors:

```swift
private func startReading() {
    guard let outputPipe = outputPipe else { return }
    
    let fileHandle = outputPipe.fileHandleForReading
    
    fileHandle.readabilityHandler = { [weak self] handle in
        let data = handle.availableData
        
        guard !data.isEmpty else { return }
        
        // Split data by newlines (JSON-RPC over stdio)
        let string = String(data: data, encoding: .utf8) ?? ""
        let lines = string.components(separatedBy: .newlines).filter { !$0.isEmpty }
        
        for line in lines {
            self?.processLine(line)
        }
    }
}

private func processLine(_ line: String) {
    guard let data = line.data(using: .utf8) else { return }
    
    do {
        let message = try JSONDecoder().decode(MCPMessage.self, from: data)
        
        if let id = message.id {
            // This is a response to a request
            handleResponse(message)
        } else {
            // This is a notification from server
            handleNotification(message)
        }
    } catch {
        print("❌ Failed to parse MCP message: \(error)")
        print("📄 Raw line: \(line)")
    }
}

private func handleResponse(_ message: MCPMessage) {
    guard let id = message.id else { return }
    
    if let completion = pendingRequests.removeValue(forKey: id) {
        if let error = message.error {
            completion(.failure(error))
        } else {
            completion(.success(message))
        }
    }
}

private func handleNotification(_ message: MCPMessage) {
    // Handle server notifications (progress updates, etc.)
    if let method = message.method {
        print("📢 Received notification: \(method)")
    }
}
```

## 🔧 Step 4: Add Debug Logging and Monitoring

### Problem
No visibility into communication issues

### Solution
Add comprehensive debug logging:

```swift
class MCPClient: ObservableObject {
    private let debugMode = true
    
    private func debugLog(_ message: String) {
        if debugMode {
            print("🔍 MCP[\(serverConfig.name)]: \(message)")
        }
    }
    
    private func traceMessage(_ message: MCPMessage, direction: String) {
        if debugMode {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            if let data = try? encoder.encode(message),
               let json = String(data: data, encoding: .utf8) {
                print("📡 \(direction) [\(serverConfig.name)]:")
                print(json)
            }
        }
    }
    
    // Add to sendMessage function:
    func sendMessage(_ message: MCPMessage) async throws -> MCPMessage {
        traceMessage(message, direction: "SEND")
        // ... existing code ...
    }
    
    // Add to message processing:
    private func processLine(_ line: String) {
        debugLog("Received: \(line)")
        // ... existing code ...
    }
}
```

## 🔧 Step 5: Test and Validate Each Server

### Test Script
Create a test function to validate each MCP server:

```swift
func testMCPServer(_ serverName: String) async {
    guard let client = mcpClients[serverName] else {
        print("❌ No client for server: \(serverName)")
        return
    }
    
    do {
        // Test basic connectivity
        let connected = client.isConnected
        print("🔗 \(serverName) connected: \(connected)")
        
        if connected {
            // Test tool listing
            let toolsMessage = MCPMessage(
                id: UUID().uuidString,
                method: "tools/list"
            )
            let response = try await client.sendMessage(toolsMessage)
            print("✅ \(serverName) tools list successful")
        }
    } catch {
        print("❌ \(serverName) test failed: \(error)")
    }
}
```

## 🔧 Step 6: Update JavaScript Bridge

### Problem
JavaScript may not receive MCP responses correctly

### Solution
Update the message handlers in `OllamaChat.swift:367-420`:

```swift
func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    switch message.name {
    case "sendMCPMessage":
        handleMCPMessage(message)
    case "getMCPServers":
        handleGetMCPServers(message)  
    case "getMCPTools":
        handleGetMCPTools(message)
    default:
        break
    }
}

private func handleMCPMessage(_ message: WKScriptMessage) {
    guard let body = message.body as? [String: Any],
          let prompt = body["prompt"] as? String,
          let model = body["model"] as? String,
          let requestId = body["requestId"] as? String else {
        return
    }
    
    Task {
        let response = await mcpServiceManager?.sendMessage(prompt: prompt, model: model)
        
        await MainActor.run {
            let result = response ?? "No response from MCP services"
            let jsCall = "window.mcpResponse('\(requestId)', '\(result.replacingOccurrences(of: "'", with: "\\'"))');"
            webView.evaluateJavaScript(jsCall)
        }
    }
}
```

## 🔧 Step 7: Validation and Testing

### Manual Testing Steps
1. **Start App**: Verify no crashes during MCP initialization
2. **Check Console**: Look for successful handshake messages for each server
3. **Test Settings**: Open Settings window, verify all servers show as "Connected"
4. **Test Chat**: Send a message that should trigger MCP tool usage
5. **Monitor Logs**: Watch for tool discovery and execution logs

### Expected Console Output
```
🔧 Loaded 6 MCP servers from config
🚀 Connecting to MCP server: context7
🔍 MCP[context7]: Sending initialize request
📡 SEND [context7]: {"jsonrpc":"2.0","id":"...","method":"initialize",...}
📡 RECV [context7]: {"jsonrpc":"2.0","id":"...","result":{...}}
🔍 MCP[context7]: Sending initialized notification  
📡 SEND [context7]: {"jsonrpc":"2.0","method":"initialized"}
🔍 MCP[context7]: Discovering capabilities
✅ Connected to MCP server: context7
```

## 🚨 Common Issues and Solutions

### Issue 1: "Process terminated unexpectedly"
- **Cause**: Invalid command/args in config
- **Solution**: Test server manually with same command
- **Debug**: Check stderr output

### Issue 2: "Timeout during initialization"  
- **Cause**: Server not responding to handshake
- **Solution**: Verify server supports MCP protocol version 2024-11-05
- **Debug**: Check message format with traceMessage

### Issue 3: "Tools not discovered"
- **Cause**: Missing tools/list call or wrong method name
- **Solution**: Use exact method names from MCP spec
- **Debug**: Check server documentation for supported methods

### Issue 4: "No response to JavaScript"
- **Cause**: Async response not reaching WebView
- **Solution**: Ensure MainActor.run wrapper for UI updates
- **Debug**: Add console.log in JavaScript to trace calls

## ✅ Success Criteria
- [ ] All 6 MCP servers connect successfully
- [ ] Complete handshake logged for each server
- [ ] Tools/resources discovered for each server
- [ ] JavaScript bridge receives MCP responses
- [ ] Chat functionality works with MCP integration
- [ ] Fallback to direct Ollama works when MCP fails

## 📚 Resources
- MCP Protocol Spec: https://spec.modelcontextprotocol.io/
- JSON-RPC 2.0 Spec: https://www.jsonrpc.org/specification
- Working Python examples in `MCP-SDK-Python-Basics/`