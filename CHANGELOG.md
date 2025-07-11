# Changelog

## Version 0.8.3 - 2025-01-11

### 🏗️ Modular Architecture Implementation
- **System Prompt Modularization**: Successfully integrated `system-prompt.swift` into main application
  - Replaced hardcoded JavaScript functions with modular components
  - Created `SystemPromptBuilder`, `ToolCallProcessor`, `MCPIntegrationUtilities`, and `MessageProcessor` classes
  - Implemented dynamic JavaScript injection for maintainable code structure

### 🆕 Llama 3.2 Tool Calling Format
- **New Tool Calling Syntax**: Replaced XML-based format with Llama 3.2 native format
  - **Old Format**: `<tool_call><tool_name>NAME</tool_name><arguments>{"param": "value"}</arguments></tool_call>`
  - **New Format**: `[func_name(param1=value1, param2=value2)]`
  - More natural and compact syntax for modern LLM models

### 🔄 Enhanced Tool Processing
- **Follow-up LLM Integration**: Implemented proper tool result processing workflow
  - Tool calls are executed invisibly in background
  - Results are fed back to LLM for natural language responses
  - Eliminates raw "Tool Result" displays to users
  - Added `makeFollowUpLLMCall()` function for seamless integration

### 🐛 Bug Fixes
- **JavaScript Function Conflicts**: Resolved duplicate function definitions
  - Removed conflicting functions from `system-prompt.swift` modules
  - Fixed `handleMCPToolResponse`, `updateMCPServers`, and `updateMCPTools` duplicates
  - Ensured proper function availability across modules

### 📦 Build System Updates
- **Enhanced Build Script**: Updated `build_app.sh` to include new modules
  - Added `system-prompt.swift` to compilation process
  - Removed hashbang line for proper module compilation
  - Maintained compatibility with existing build workflow

### ⚠️ Known Issues
- **Tool Call Recognition**: LLM may not consistently recognize available tools
- **System Prompt Delivery**: Verification needed for proper system prompt integration
- **Tool Call Execution**: Further testing required for end-to-end tool calling workflow

### 🔧 Technical Improvements
- **Code Maintainability**: Separated concerns into logical modules
- **JavaScript Architecture**: Clean separation between Swift and JavaScript components
- **Error Handling**: Improved debugging and error tracking for tool calls
- **Function Isolation**: Prevented JavaScript conflicts through proper module design

### 📋 Files Modified
```
├── OllamaChat.swift           # Updated with modular JavaScript injection
├── system-prompt.swift        # New modular system prompt architecture
├── build_app.sh              # Updated to include new modules
└── CHANGELOG.md              # This update
```

### 🎯 Next Steps
- Debug system prompt delivery to LLM
- Verify tool call recognition and execution
- Optimize tool calling workflow for better reliability
- Test with different LLM models for compatibility

---

## Version 0.8.2 - 2025-01-11

### 🔧 Swift Compilation Fixes
- **Entry Point Restoration**: Fixed `@main` struct for proper app initialization
- **Type Annotation Fix**: Resolved `nil` parameter issue in settings window
- **Build Process Verification**: Ensured proper compilation with `./build_app.sh`

---

## Version 0.8.1 - 2025-01-11

### 🔧 MCP Server Discovery Fix
- **PATH Environment Enhancement**: Fixed MCP server discovery for Finder launches
- **Node.js Path Integration**: Automatically adds missing Node.js paths
- **Dual Launch Support**: Works from both Terminal and Finder

---

## Version 0.8.0 - 2025-01-07

### 🚀 Major Features
- **Modular Architecture**: Successfully refactored monolithic OllamaChat.swift (3000+ lines) into 6 logical modules:
  - `Models.swift` - Data structures and MCP protocol models
  - `MCP-connector.swift` - MCP client implementation and communication
  - `ViewControllers.swift` - UI controllers and WebKit integration
  - `Utilities.swift` - Helper functions and utilities
  - `connector.swift` - General connection management
  - `system-prompt.swift` - AI system prompt generation

### 🐛 Bug Fixes
- **Critical MCP Parameter Fix**: Resolved MCP tool call parameter validation errors
  - Fixed parameter type validation (numbers vs strings)
  - Updated system prompt with explicit parameter rules
  - Ensured `head` and `tail` parameters are passed as numbers, not strings
- **MCP Server Discovery Fix**: Resolved MCP server initialization issue in compiled app
  - Fixed configuration path resolution differences between script and compiled execution
  - Added comprehensive debug logging for MCP configuration loading
  - Ensured MCP servers work correctly in both development and production environments

### 🎨 UI/UX Improvements
- **Clean Startup Experience**: Removed debug output from WebKit chat interface
  - Eliminated auto-selection LLM messages
  - Removed MCP server connection status messages
  - Removed MCP tools availability notifications
  - Removed MCP initialization messages
  - All debug information now only appears in console logs

### 🔧 Technical Improvements
- **Build System**: Updated build script to handle multiple file versions
- **Code Organization**: Improved separation of concerns and maintainability
- **Error Handling**: Enhanced MCP error handling and timeout management
- **Documentation**: Added comprehensive inline documentation

### 📋 Files Structure
```
├── OllamaChat.swift           # Main working version (with fixes)
├── Models.swift               # Data models and structures
├── MCP-connector.swift        # MCP client implementation
├── ViewControllers.swift      # UI and WebKit controllers
├── Utilities.swift            # Helper functions
├── connector.swift            # Connection management
├── system-prompt.swift        # AI prompt generation
├── build_app.sh              # Updated build script
└── CHANGELOG.md              # This file
```

### ✅ Verified Functionality
- MCP server connections working correctly
- Tool calls with proper parameter validation
- WebKit interface clean and professional
- Application compiles and runs successfully
- All refactored modules maintain compatibility

### 🔄 Migration Notes
- Original monolithic file preserved as backup
- Modular components ready for future integration
- Build system supports both original and refactored versions
- No breaking changes to existing functionality

---

## Previous Versions
- Version 0.7.x - Initial MCP integration and WebKit implementation
- Version 0.6.x - Basic Ollama chat functionality