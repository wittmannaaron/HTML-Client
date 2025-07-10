# CLAUDE.md - OllamaChat Enhancement Project

## 🎯 Overview
Transform OllamaChat from basic WebKit chat to full-featured MCP-enabled client with production-ready UI/UX.

## 🚀 Main Tasks

### 1. Copy/Paste Integration
**Goal:** Enable system-wide copy/paste functionality
- Implement WebKit-to-macOS clipboard bridge
- Add keyboard shortcuts (Cmd+C, Cmd+V)
- Support text selection in chat messages
- Handle rich text preservation

### 2. macOS Application Menu
**Goal:** Native app menu with system language support
- Create standard macOS menu structure (File, Edit, View)
- Implement system locale menu strings (NSLocalizedString)
- Add essential menu items: Quit, Copy, Paste, Select All
- Enable menu state management (enabled/disabled states)

### 3. Enhanced Markdown Rendering
**Goal:** Full HTML rendering with WebKit capabilities
- Integrate markdown-to-HTML conversion (marked.js or similar)
- Support tables, images, code blocks with syntax highlighting
- Implement math rendering (KaTeX/MathJax)
- Add CSS styling for rich content presentation

### 4. MCP Client Integration
**Goal:** Replace Ollama direct connection with MCP protocol
- Implement MCP client in Swift/JavaScript
- Create config file parser (claude_desktop_config.json format)
- Build settings UI for MCP server management
- Add server toggle functionality (enable/disable per server)
- Implement tool discovery and execution

## 🛠️ Technical Implementation

### MCP Architecture
```
WebKit JavaScript ↔ Swift Bridge ↔ MCP Client ↔ MCP Servers
```

### Config Structure
```json
{
  "mcpServers": {
    "ollama": {
      "command": "npx",
      "args": ["-y", "@anthropic/mcp-server-ollama"],
      "enabled": true
    }
  }
}
```

### Development Tools Integration
- **context7:** MCP client implementation guidance
- **taskmaster-ai:** Task breakdown and project management  
- **project-memory:** Store critical implementation insights
- **dolpin-mcp**: Python MCP Library, use if python code is needed.
- **ollama**: Python ollama Library, use if python is needed

## 📝 Documentation Requirements
- Update README.md with new features
- Document MCP configuration format
- Create troubleshooting guide for MCP connections
- Add screenshots for menu/UI elements

## 🔄 Git Strategy
- Feature branches for each main task
- Atomic commits with clear messages
- Regular integration testing
- Maintain clean history

## 🎯 Success Criteria
- ✅ Native macOS app experience
- ✅ Full copy/paste functionality
- ✅ Rich content rendering (tables, images)
- ✅ MCP server integration with UI management
- ✅ Configurable server connections
- ✅ Production-ready documentation

## 📋 Dependencies
- Swift: WebKit, Cocoa frameworks
- JavaScript: marked.js, highlight.js, KaTeX
- MCP: Protocol implementation (TypeScript/Python server compatibility)
- Config: JSON parsing and validation

## ⚡ Quick Start Approach
1. Start with Copy/Paste (immediate UX improvement)
2. Add basic app menu (foundation for settings)
3. Enhance markdown rendering (visible feature)
4. Implement MCP integration (major architecture change)

Each task builds foundation for the next, ensuring working app throughout development.
