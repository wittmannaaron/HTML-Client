# MCP Client-Server Communication Fix - Task List

## 🎯 Problem Summary
MCP servers show as "enabled" but don't communicate with LLM. Root cause: Swift MCP client has 3 critical protocol violations preventing handshake completion.

## 🔧 Required Fixes (Priority Order)

### ✅ Task 1: Fix MCPMessage Structure
**File**: `OllamaChat.swift:1230-1250`
**Issue**: Missing required `jsonrpc: "2.0"` field
**Action**: Add `let jsonrpc: String = "2.0"` to MCPMessage struct

### ✅ Task 2: Complete MCP Handshake
**File**: `OllamaChat.swift:1287-1300` 
**Issue**: Only sends `initialize`, missing `initialized` notification
**Action**: Add `initialized` notification after receiving initialize response

### ✅ Task 3: Implement Tool Discovery
**File**: `OllamaChat.swift:1287-1300`
**Issue**: No `tools/list` or `resources/list` calls after handshake
**Action**: Add capability discovery after handshake completion

### ✅ Task 4: Add Debug Logging
**File**: Throughout MCPClient class
**Issue**: No visibility into communication issues
**Action**: Add message tracing and error logging

### ✅ Task 5: Fix Message Parsing
**File**: `OllamaChat.swift:1104-1150`
**Issue**: May not handle all JSON-RPC response types
**Action**: Enhance startReading() for responses, notifications, errors

### ✅ Task 6: Test Each Server
**Action**: Validate fix with all 6 configured MCP servers
**Expected**: Console shows successful handshake for each server

## 🧪 Testing Strategy

### Phase 1: Manual Server Test
```bash
echo '{"jsonrpc":"2.0","id":"1","method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}' | npx -y @modelcontextprotocol/server-filesystem /Users/aaron/Projects
```

### Phase 2: Swift Protocol Test
- Add debug logging to MCPClient
- Monitor console for proper JSON-RPC messages
- Verify handshake sequence completion

### Phase 3: Integration Test  
- Test Settings window shows "Connected" status
- Test chat functionality with MCP-enhanced responses
- Verify fallback to direct Ollama still works

## 📊 Success Criteria
- [ ] All 6 servers connect successfully
- [ ] Console shows complete handshake logs
- [ ] Settings window displays "Connected" status
- [ ] Chat works with MCP tool integration
- [ ] No "No MCP response received" errors

## 🚨 Key Files to Modify
- **Primary**: `OllamaChat.swift` (lines 1230-1300, 1104-1150)
- **Test**: Console output and Settings window
- **Reference**: `MCP_SOLUTION_STEPS.md` for detailed implementation

## 📚 Supporting Documents
- **Detailed steps**: `MCP_SOLUTION_STEPS.md`
- **Test plan**: `MCP_DEBUG_TEST_PLAN.md` 
- **Flow diagram**: `MCP_COMMUNICATION_FLOW.md`
- **Current status**: `MCP_INTEGRATION_STATUS_ANALYSIS.md`

## 🎯 Expected Timeline
- **Task 1-3**: 30-45 minutes (core protocol fixes)
- **Task 4-5**: 15-30 minutes (debugging and parsing)
- **Task 6**: 15 minutes (testing and validation)
- **Total**: ~1-1.5 hours for complete fix

## 🔍 Quick Validation Commands
```bash
# Check if servers start manually
npx -y @modelcontextprotocol/server-filesystem /Users/aaron/Projects

# Monitor app console during startup
# Look for: "✅ Connected to MCP server: [name]"
```

**Next Session Goal**: Complete Tasks 1-3 to establish basic MCP communication, then validate with one server before applying to all 6.