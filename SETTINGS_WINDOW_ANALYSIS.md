# Settings Window Implementation Analysis & Documentation

## 📋 Project Status
- **Current Version**: 0.8rc1 (rolled back from failed attempts)
- **Working Features**: Native menus, copy/paste, markdown rendering, MCP client architecture
- **Failed Features**: Settings window MCP server management

## 🎯 What We Were Working On

### Primary Goals
1. **MCP Server Configuration Management** - Display servers from claude_desktop_config.json
2. **Settings Window Functionality** - Browse, edit, reload config files  
3. **Clean Window Lifecycle** - Open/close Settings without crashes
4. **UI Integration** - Table view showing server status and commands

### Critical Issues Encountered
1. **Empty MCP server list** - Config file not loading despite existing at correct path
2. **Settings window crash on close** - Application terminates when closing Settings
3. **Edit Config button not working** - Config file doesn't open in default editor
4. **Browse functionality broken** - File selection doesn't update displayed path

## 🔍 Root Cause Analysis

### Primary Issue: Architecture Problem
- **No clear separation** between Settings window and main application
- **Shared state management** causing memory conflicts  
- **Parent-child process dependencies** between MCP services and UI management
- **Table view delegate/datasource tied to main AppDelegate** instead of separate controller

### Secondary Issues: Memory Management
- **NSWindowDelegate cleanup order** - Delegates cleaned up after objects deallocated
- **Table view references** - Strong references causing retain cycles
- **MCP client lifecycle** - Services tied to UI lifecycle inappropriately

## 📚 Documentation Sources Found

### NSWindowDelegate Best Practices
**Source**: Stack Overflow + Apple Developer Forums
- **Key Insight**: "NSWindow delegate property is 'unsafe unowned' - if window controller deallocates before window, crash occurs"
- **Solution**: "Set delegate to nil in windowWillClose or use separate window controller"
- **URL References**:
  - https://stackoverflow.com/questions/78683776/programmatically-created-nswindow-crashes-upon-close
  - https://developer.apple.com/forums/thread/77864

### Memory Management Issues
- **Pattern**: EXC_BAD_ACCESS from double deallocation
- **Cause**: Window Manager keeps references that outlive app objects
- **Fix**: Nil out all delegate references before cleanup
- **Timing Issue**: Deallocations cascade when window closes due to interrelated objects

## 🐛 Specific Problems Identified

### 1. Config Loading Failure
```swift
// PROBLEM: Path resolution failing
func getCurrentConfigPath() -> String {
    let projectConfig = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    // FileManager.default.currentDirectoryPath != actual execution directory
}

// ATTEMPTED FIX: Hardcoded absolute path  
let absolutePath = "/Users/aaron/Projects/HTML-Client/claude_desktop_config.json"
// Still failed - suggests deeper architectural issue
```

**Debug Output Showed**:
- ✅ File exists at correct path
- ✅ File readable (1176 bytes)
- ✅ JSON parsing successful  
- ✅ 5 MCP servers found and loaded
- ❌ UI not updating despite successful data loading

### 2. Crash on Close
```swift
// PROBLEM: Delegate cleanup order
func windowWillClose(_ notification: Notification) {
    // Table view trying to access deallocated delegate
    tableView.dataSource = nil  // Too late - already deallocating
}

// ROOT CAUSE: Shared AppDelegate handling both main app AND settings
@objc class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, 
                        WKUIDelegate, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate
```

**Crash Pattern**: EXC_BAD_ACCESS (SIGSEGV) at 0x0000000000000020
- **Analysis**: Null pointer dereference during window cleanup
- **Cause**: AppDelegate being cleaned up while Settings window still references it

### 3. Architecture Anti-Pattern
- **Main AppDelegate** handling too many responsibilities
- **Settings window** directly references main app state
- **MCP services** potentially tied to UI lifecycle  
- **No separation of concerns** between data, UI, and service layers

## 🏗️ Recommended Architecture (For Future)

### Separate Controllers Pattern
```swift
// Main app controller
class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate

// Dedicated settings controller
class SettingsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    var mcpConfigManager: MCPConfigManager
    var servers: [MCPServerConfig] = []
}

// Separate MCP service manager  
class MCPServiceManager: ObservableObject {
    // Independent of UI lifecycle
}
```

### Clean Separation
1. **Data Layer**: MCPServiceManager (independent of UI)
2. **UI Layer**: SettingsWindowController (owns its window lifecycle)  
3. **App Layer**: AppDelegate (coordinates between layers)

### Implementation Plan
1. Create `SettingsWindowController` as separate class
2. Move all Settings-related code out of AppDelegate
3. Implement proper delegate pattern between controllers
4. Create independent MCPConfigManager for file operations
5. Test each component in isolation

## 🔄 Version 0.8rc1 Status

### What Works ✅
- **Native macOS menu system** with proper keyboard shortcuts
- **Copy/paste functionality** with proper string escaping for newlines
- **Markdown rendering** with marked.js and highlight.js  
- **External link handling** opens in default browser via NSWorkspace
- **Complete MCP client architecture** with JSON-RPC 2.0 implementation
- **Settings menu item** triggers Settings window creation

### What Needs Implementation ⚠️
- **Settings window MCP server loading** and display
- **Config file management** (browse, edit, reload functions)
- **Table view population** with actual server data
- **Window lifecycle management** without crashes

## 📝 Lessons Learned

### Technical Insights
1. **Path Resolution**: FileManager.default.currentDirectoryPath unreliable during Swift script execution
2. **Delegate Patterns**: Shared delegates between multiple windows cause memory conflicts
3. **UI Updates**: Data loading success ≠ UI update success without proper view refresh
4. **Window Management**: NSWindow delegate must be properly managed to prevent crashes

### Architecture Insights  
1. **Single Responsibility**: AppDelegate should not handle Settings window details
2. **Lifecycle Independence**: UI components should not depend on main app lifecycle
3. **State Management**: Each window should manage its own state independently
4. **Error Handling**: File operations need robust error handling with user feedback

## 🚀 Next Steps

1. **Start from 0.8rc1 commit** ✅ (completed)
2. **Implement SettingsWindowController as separate class**
3. **Create MCPConfigManager as independent service**  
4. **Use delegation pattern between controllers**
5. **Test each component in isolation**
6. **Add comprehensive error handling**
7. **Implement proper window lifecycle management**

## 📊 File Status

### Key Files
- `OllamaChat.swift` - Main application (rolled back to v0.8rc1)
- `claude_desktop_config.json` - MCP server configuration (confirmed working)
- `CLAUDE.md` - Project requirements and task breakdown

### Git Status
- **Current HEAD**: d43f4dc v0.8rc1: Complete MCP Client Architecture Implementation  
- **Previous broken attempts**: Reverted and documented
- **Clean state**: Ready for proper Settings window implementation

---

*Document created: 2025-07-10*  
*Last updated: After rollback to v0.8rc1*  
*Status: Ready for clean restart with proper architecture*