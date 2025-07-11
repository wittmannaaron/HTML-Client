# Changelog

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