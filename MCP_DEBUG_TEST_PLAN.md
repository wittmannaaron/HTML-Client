# MCP Client-Server Communication Debug Test Plan

## 🎯 Objective
Systematically debug and fix the MCP client-server communication in OllamaChat Swift application.

## 📊 Test Categories

### Phase 1: Process & Connection Tests
**Goal**: Verify MCP server processes start and basic communication pipes work

#### Test 1.1: Process Verification
```bash
# Manually start MCP servers to verify they work
npx -y @modelcontextprotocol/server-filesystem /Users/aaron/Projects
npx -y @upstash/context7-mcp@latest
```
**Expected**: Servers should start without errors and wait for stdin input

#### Test 1.2: Manual JSON-RPC Communication
```bash
# Test manual JSON-RPC with filesystem server
echo '{"jsonrpc": "2.0", "id": "1", "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "test", "version": "1.0"}}}' | npx -y @modelcontextprotocol/server-filesystem /Users/aaron/Projects
```
**Expected**: Should receive initialization response

#### Test 1.3: Swift Process Creation
**Location**: `OllamaChat.swift:1006-1020`
- Verify Process arguments are correct
- Check pipe setup and data flow
- Monitor stderr for error messages

### Phase 2: Protocol Compliance Tests
**Goal**: Ensure MCP protocol messages follow specification exactly

#### Test 2.1: Message Structure Validation
**Current Issue**: `OllamaChat.swift:1287-1300`
```swift
// Current (incorrect):
let initMessage = MCPMessage(
    id: UUID().uuidString,
    method: "initialize",
    params: params
)

// Should be:
let initMessage = MCPMessage(
    jsonrpc: "2.0",           // Missing!
    id: UUID().uuidString,
    method: "initialize",
    params: params
)
```

#### Test 2.2: Complete Handshake Sequence
**Missing**: `initialized` notification after `initialize` response
```swift
// After receiving initialize response, must send:
let initializedNotification = MCPMessage(
    jsonrpc: "2.0",
    method: "initialized",
    params: nil  // Notification has no params
)
```

#### Test 2.3: Tool Discovery Sequence
**Missing**: Immediate tool/resource discovery after handshake
```swift
// After handshake completion:
1. Send list_tools request
2. Send list_resources request  
3. Store results for later use
```

### Phase 3: Communication Flow Tests
**Goal**: Verify message routing and response handling

#### Test 3.1: Message ID Tracking
**Location**: `OllamaChat.swift:1302-1340`
- Verify pendingRequests dictionary is working
- Check continuation resolution
- Test timeout handling

#### Test 3.2: Async Message Handling
**Location**: `OllamaChat.swift:1104-1150`
- Test `startReading()` function
- Verify JSON parsing of server responses
- Check message routing to handlers

#### Test 3.3: Error Propagation
- Test connection failures
- Test timeout scenarios  
- Test malformed message handling

### Phase 4: Integration Tests
**Goal**: End-to-end communication verification

#### Test 4.1: Simple Tool Call
1. Connect to filesystem server
2. Complete handshake
3. List tools
4. Call `read_file` tool
5. Verify response

#### Test 4.2: Multiple Server Management
1. Connect to multiple servers simultaneously
2. Verify independent operation
3. Test concurrent tool calls

#### Test 4.3: JavaScript Bridge Integration
**Location**: `OllamaChat.swift:367-420`
- Test `sendMCPMessage` handler
- Verify response delivery to JavaScript
- Test timeout fallback to direct Ollama

## 🔧 Debug Tools Setup

### Debug Logging Enhancement
Add to MCPClient class:
```swift
private let debugMode = true

private func debugLog(_ message: String) {
    if debugMode {
        print("🔍 MCP Debug: \(message)")
    }
}
```

### Message Tracing
```swift
private func traceMessage(_ message: MCPMessage, direction: String) {
    if debugMode {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(message),
           let json = String(data: data, encoding: .utf8) {
            print("📡 \(direction): \(json)")
        }
    }
}
```

### Process Monitoring
```swift
private func monitorProcess() {
    guard let process = process else { return }
    
    if let errorPipe = process.standardError as? Pipe {
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let errorString = String(data: data, encoding: .utf8), !errorString.isEmpty {
                print("🚨 MCP Server Error: \(errorString)")
            }
        }
    }
}
```

## 📈 Success Criteria

### Phase 1 Success:
- [ ] All MCP servers start manually without errors
- [ ] Manual JSON-RPC communication works
- [ ] Swift Process creation succeeds with correct arguments

### Phase 2 Success:
- [ ] Messages include `jsonrpc: "2.0"` field
- [ ] Complete handshake: initialize → response → initialized
- [ ] Tool discovery works: list_tools and list_resources

### Phase 3 Success:
- [ ] Message ID tracking works correctly
- [ ] Async message parsing and routing works
- [ ] Error handling doesn't block communication

### Phase 4 Success:
- [ ] Simple tool calls work end-to-end
- [ ] Multiple servers work independently
- [ ] JavaScript bridge delivers responses correctly
- [ ] Fallback to direct Ollama works when MCP fails

## 🚨 Known Issues to Fix

1. **MCPMessage Structure**: Missing `jsonrpc` field
2. **Incomplete Handshake**: Missing `initialized` notification
3. **No Tool Discovery**: Missing `list_tools`/`list_resources` calls
4. **Response Parsing**: May not handle all MCP response types
5. **Error Propagation**: Errors may not bubble up correctly

## 📝 Test Execution Order

1. Run Phase 1 tests to verify basic process and communication
2. Fix MCPMessage structure and protocol compliance (Phase 2)
3. Test communication flow with fixes (Phase 3)
4. Verify end-to-end integration (Phase 4)
5. Test with all 6 configured MCP servers
6. Verify JavaScript bridge and UI integration

Each phase must pass before proceeding to the next phase.