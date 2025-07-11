// ViewControllers.swift - UI Controllers

import Cocoa

// MARK: - Settings Window Controller

class SettingsWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private var mcpConfigManager = MCPConfigManager()
    private var servers: [MCPServerConfig] = []
    private var tableView: NSTableView!
    private var configPathField: NSTextField!
    private var statusLabel: NSTextField!
    
    override func loadWindow() {
        let settingsRect = NSRect(x: 0, y: 0, width: 600, height: 500)
        let settingsWindow = NSWindow(
            contentRect: settingsRect,
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        
        settingsWindow.title = "Settings"
        settingsWindow.level = .floating
        settingsWindow.delegate = self
        self.window = settingsWindow
        
        setupSettingsContent()
        loadMCPServers()
    }
    
    private func setupSettingsContent() {
        guard let window = window else { return }
        
        let contentView = NSView(frame: window.contentRect(forFrameRect: window.frame))
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        
        // Title label
        let titleLabel = NSTextField(labelWithString: "MCP Server Configuration")
        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.frame = NSRect(x: 20, y: 450, width: 560, height: 25)
        contentView.addSubview(titleLabel)
        
        // Description label
        let descLabel = NSTextField(labelWithString: "Manage Model Context Protocol (MCP) servers for enhanced AI capabilities.")
        descLabel.font = NSFont.systemFont(ofSize: 12)
        descLabel.textColor = NSColor.secondaryLabelColor
        descLabel.frame = NSRect(x: 20, y: 425, width: 560, height: 20)
        contentView.addSubview(descLabel)
        
        // Config file path label
        let configPathLabel = NSTextField(labelWithString: "Configuration File:")
        configPathLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        configPathLabel.frame = NSRect(x: 20, y: 390, width: 120, height: 20)
        contentView.addSubview(configPathLabel)
        
        // Config file path field
        configPathField = NSTextField()
        configPathField.stringValue = mcpConfigManager.getCurrentConfigPath()
        configPathField.isEditable = false
        configPathField.backgroundColor = NSColor.controlBackgroundColor
        configPathField.frame = NSRect(x: 145, y: 388, width: 350, height: 22)
        contentView.addSubview(configPathField)
        
        // Browse button
        let browseButton = NSButton(title: "Browse...", target: self, action: #selector(browseConfigFile))
        browseButton.frame = NSRect(x: 505, y: 386, width: 75, height: 25)
        contentView.addSubview(browseButton)
        
        // Edit config button
        let editButton = NSButton(title: "Edit Config", target: self, action: #selector(editConfigFile))
        editButton.frame = NSRect(x: 20, y: 350, width: 100, height: 25)
        contentView.addSubview(editButton)
        
        // Reload config button
        let reloadButton = NSButton(title: "Reload Config", target: self, action: #selector(reloadConfigFile))
        reloadButton.frame = NSRect(x: 130, y: 350, width: 110, height: 25)
        contentView.addSubview(reloadButton)
        
        // Server list label
        let serverListLabel = NSTextField(labelWithString: "Available MCP Servers:")
        serverListLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        serverListLabel.frame = NSRect(x: 20, y: 310, width: 200, height: 20)
        contentView.addSubview(serverListLabel)
        
        // Server table view
        let scrollView = NSScrollView(frame: NSRect(x: 20, y: 80, width: 560, height: 220))
        tableView = NSTableView()
        
        // Configure table columns
        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "Server Name"
        nameColumn.width = 150
        tableView.addTableColumn(nameColumn)
        
        let statusColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("status"))
        statusColumn.title = "Status"
        statusColumn.width = 100
        tableView.addTableColumn(statusColumn)
        
        let commandColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("command"))
        commandColumn.title = "Command"
        commandColumn.width = 300
        tableView.addTableColumn(commandColumn)
        
        tableView.headerView?.wantsLayer = true
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.dataSource = self
        tableView.delegate = self
        
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        contentView.addSubview(scrollView)
        
        // Status label
        statusLabel = NSTextField(labelWithString: "Ready to configure MCP servers")
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = NSColor.secondaryLabelColor
        statusLabel.frame = NSRect(x: 20, y: 50, width: 400, height: 20)
        contentView.addSubview(statusLabel)
        
        // Close button
        let closeButton = NSButton(title: "Close", target: self, action: #selector(closeSettings))
        closeButton.frame = NSRect(x: 505, y: 20, width: 75, height: 25)
        contentView.addSubview(closeButton)
        
        window.contentView = contentView
    }
    
    private func loadMCPServers() {
        do {
            servers = try mcpConfigManager.loadMCPServers()
            DispatchQueue.main.async {
                self.tableView.reloadData()
                self.statusLabel.stringValue = "Loaded \(self.servers.count) MCP servers"
            }
        } catch {
            DispatchQueue.main.async {
                self.statusLabel.stringValue = "Error loading config: \(error.localizedDescription)"
            }
        }
    }
    
    // MARK: - Button Actions
    
    @objc private func browseConfigFile() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Select MCP Configuration File"
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        
        if openPanel.runModal() == .OK {
            if let url = openPanel.url {
                mcpConfigManager.setConfigPath(url.path)
                configPathField.stringValue = url.path
                loadMCPServers()
            }
        }
    }
    
    @objc private func editConfigFile() {
        let configPath = mcpConfigManager.getCurrentConfigPath()
        let configURL = URL(fileURLWithPath: configPath)
        NSWorkspace.shared.open(configURL)
    }
    
    @objc private func reloadConfigFile() {
        loadMCPServers()
    }
    
    @objc private func closeSettings() {
        window?.close()
    }
    
    // MARK: - NSTableViewDataSource
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return servers.count
    }
    
    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard row < servers.count else { return nil }
        let server = servers[row]
        
        switch tableColumn?.identifier.rawValue {
        case "name":
            return server.name
        case "status":
            return server.enabled ? "Enabled" : "Disabled"
        case "command":
            let fullCommand = ([server.command] + server.args).joined(separator: " ")
            return fullCommand
        default:
            return nil
        }
    }
    
    // MARK: - NSWindowDelegate
    
    func windowWillClose(_ notification: Notification) {
        // Clean up references to prevent crashes
        tableView.dataSource = nil
        tableView.delegate = nil
    }
}