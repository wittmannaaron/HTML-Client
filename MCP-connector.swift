// MCP-connector.swift - MCP client implementation

import Foundation
import Cocoa

// MARK: - MCP Service Manager

protocol MCPServiceManagerDelegate: AnyObject {
    func mcpServiceManager(_ manager: MCPServiceManager, didConnectServer serverName: String)
    func mcpServiceManager(_ manager: MCPServiceManager, didDisconnectServer serverName: String, error: Error?)
}

class MCPServiceManager: ObservableObject {
    weak var delegate: MCPServiceManagerDelegate?
    private var mcpClients: [String: MCPClient] = [:]
    private var configManager = MCPConfigManager()
    private var servers: [MCPServerConfig] = []
    
    @Published var connectionStatus: [String: Bool] = [:]
    
    deinit {
        // Note: Cannot call async methods in deinit, cleanup will happen in applicationWillTerminate
    }
    
    func initializeMCPClients() async {
        do {
            servers = try configManager.loadMCPServers()
            print("🔧 Loaded \(servers.count) MCP servers from config")
            
            // Initialize real MCP client connections
            for server in servers where server.enabled {
                print("🚀 Connecting to MCP server: \(server.name)")
                
                let client = MCPClient(serverConfig: server)
                mcpClients[server.name] = client
                
                // Try connecting with retry logic
                var retryCount = 0
                let maxRetries = 3
                var lastError: Error?
                
                while retryCount < maxRetries {
                    do {
                        try await client.connect()
                        await MainActor.run {
                            connectionStatus[server.name] = true
                        }
                        delegate?.mcpServiceManager(self, didConnectServer: server.name)
                        print("✅ Connected to MCP server: \(server.name)")
                        break // Success, exit retry loop
                    } catch {
                        lastError = error
                        retryCount += 1
                        print("❌ Failed to connect to MCP server \(server.name) (attempt \(retryCount)/\(maxRetries)): \(error)")
                        
                        if retryCount < maxRetries {
                            // Wait before retrying (exponential backoff)
                            let delay = pow(2.0, Double(retryCount)) // 2, 4, 8 seconds
                            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        } else {
                            // Max retries reached
                            await MainActor.run {
                                connectionStatus[server.name] = false
                            }
                            delegate?.mcpServiceManager(self, didDisconnectServer: server.name, error: lastError)
                        }
                    }
                }
            }
            
            let connectedCount = connectionStatus.values.filter { $0 }.count
            print("✅ MCP Service Manager initialized with \(connectedCount)/\(servers.count) connections")
        } catch {
            print("❌ Error loading MCP servers: \(error)")
        }
    }
    
    func getAvailableServers() -> [MCPServerConfig] {
        return servers
    }
    
    func isServerConnected(_ serverName: String) -> Bool {
        return connectionStatus[serverName] ?? false
    }
    
    func sendMessage(prompt: String, model: String) async -> String? {
        print("🔧 MCPServiceManager.sendMessage called with prompt: \(prompt.prefix(50))...")
        
        // Check if any MCP servers are connected
        let connectedServers = connectionStatus.filter { $0.value }.map { $0.key }
        
        if connectedServers.isEmpty {
            print("⚠️ No MCP servers connected - falling back to direct Ollama")
            // Return nil to trigger JavaScript fallback to direct Ollama
            return nil
        }
        
        print("✅ Found \(connectedServers.count) connected MCP server(s): \(connectedServers.joined(separator: ", "))")
        
        // Try to use Ollama MCP server first for generate functionality
        if let ollamaClient = mcpClients["ollama"], connectionStatus["ollama"] == true {
            do {
                return try await callOllamaGenerate(client: ollamaClient, prompt: prompt, model: model)
            } catch {
                print("❌ Error calling Ollama MCP server: \(error) - falling back to direct Ollama")
                // Return nil to trigger JavaScript fallback to direct Ollama
                return nil
            }
        }
        
        // If no Ollama MCP server but other servers available
        if !connectedServers.isEmpty {
            print("✅ Other MCP servers connected: \(connectedServers.joined(separator: ", ")) - but no Ollama MCP, falling back to direct Ollama for chat")
            // Return nil to trigger direct Ollama fallback for chat while keeping other MCP servers available
            return nil
        }
        
        // Final fallback
        print("⚠️ No functional MCP integration - falling back to direct Ollama")
        return nil
    }
    
    func getAvailableTools() async -> [MCPToolInfo] {
        var allTools: [MCPToolInfo] = []
        
        for (serverName, client) in mcpClients {
            if connectionStatus[serverName] == true {
                do {
                    let tools = try await client.listTools()
                    for tool in tools {
                        allTools.append(MCPToolInfo(
                            name: tool.name,
                            description: tool.description,
                            server: serverName
                        ))
                    }
                } catch {
                    print("❌ Error getting tools from \(serverName): \(error)")
                }
            }
        }
        
        return allTools
    }
    
    func callTool(name: String, arguments: [String: Any]) async -> MCPResult? {
        print("🛠️ MCPServiceManager.callTool called: \(name) with args: \(arguments)")
        
        // Find which server has this tool
        for (serverName, client) in mcpClients {
            if connectionStatus[serverName] == true {
                do {
                    let tools = try await client.listTools()
                    if tools.contains(where: { $0.name == name }) {
                        print("✅ Found tool '\(name)' on server '\(serverName)', calling...")
                        let result = try await client.callTool(name: name, arguments: arguments)
                        print("✅ Tool call successful on server '\(serverName)'")
                        return result
                    }
                } catch {
                    print("❌ Error calling tool '\(name)' on server '\(serverName)': \(error)")
                    // Continue to try other servers
                }
            }
        }
        
        print("❌ Tool '\(name)' not found on any connected MCP server")
        return nil
    }
    
    private func callOllamaGenerate(client: MCPClient, prompt: String, model: String) async throws -> String {
        // Use MCP tool calling to interact with Ollama
        let result = try await client.callTool(
            name: "generate", 
            arguments: [
                "model": model,
                "prompt": prompt,
                "stream": false
            ]
        )
        
        // Parse the result and extract the response
        if let content = result.content?.first?.text {
            return content
        } else {
            throw MCPError.invalidResponse
        }
    }
    
    func disconnectAll() {
        for (serverName, client) in mcpClients {
            client.disconnect()
            Task { @MainActor in
                connectionStatus[serverName] = false
            }
            delegate?.mcpServiceManager(self, didDisconnectServer: serverName, error: nil)
        }
        mcpClients.removeAll()
    }
}

// MARK: - MCP Configuration Manager

class MCPConfigManager {
    private var configPath: String?
    
    func getCurrentConfigPath() -> String {
        if let customPath = configPath {
            return customPath
        }
        
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let standardConfigPath = homeDir.appendingPathComponent(".config/claude/claude_desktop_config.json")
        
        // Check if file exists in standard location
        if FileManager.default.fileExists(atPath: standardConfigPath.path) {
            return standardConfigPath.path
        }
        
        // Use absolute path to project directory as fallback
        let projectConfigPath = "/Users/aaron/Projects/HTML-Client/claude_desktop_config.json"
        if FileManager.default.fileExists(atPath: projectConfigPath) {
            return projectConfigPath
        }
        
        // Final fallback to current directory
        let currentDirConfig = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("claude_desktop_config.json")
        return currentDirConfig.path
    }
    
    func setConfigPath(_ path: String) {
        configPath = path
    }
    
    func loadMCPServers() throws -> [MCPServerConfig] {
        let configPath = getCurrentConfigPath()
        let configURL = URL(fileURLWithPath: configPath)
        
        guard FileManager.default.fileExists(atPath: configPath) else {
            throw MCPError(code: -1, message: "Config file not found at: \(configPath)")
        }
        
        let configData = try Data(contentsOf: configURL)
        let jsonObject = try JSONSerialization.jsonObject(with: configData, options: [])
        
        guard let configDict = jsonObject as? [String: Any],
              let mcpServersDict = configDict["mcpServers"] as? [String: Any] else {
            throw MCPError(code: -2, message: "Invalid config format - missing mcpServers")
        }
        
        var servers: [MCPServerConfig] = []
        
        for (serverName, serverData) in mcpServersDict {
            guard let serverDict = serverData as? [String: Any] else { continue }
            
            let command = serverDict["command"] as? String ?? ""
            let args = serverDict["args"] as? [String] ?? []
            let enabled = serverDict["enabled"] as? Bool ?? true
            
            let server = MCPServerConfig(
                name: serverName,
                command: command,
                args: args,
                enabled: enabled
            )
            servers.append(server)
        }
        
        return servers
    }
}

// MARK: - MCP Client Implementation

class MCPClient: ObservableObject {
    private var process: Process?
    private var inputPipe: Pipe?
    private var outputPipe: Pipe?
    private var isConnected = false
    private let serverConfig: MCPServerConfig
    private var messageHandlers: [String: (MCPMessage) -> Void] = [:]
    private var pendingRequests: [String: (Result<MCPMessage, Error>) -> Void] = [:]
    private var processMonitorTask: Task<Void, Never>?
    private let debugMode = true
    private var logFileHandle: FileHandle?
    private var messageBuffer = Data() // Buffer for incomplete messages
    
    @Published var connectionStatus: String = "Disconnected"
    @Published var lastError: String?
    
    init(serverConfig: MCPServerConfig) {
        self.serverConfig = serverConfig
    }
    
    private func debugLog(_ message: String) {
        if debugMode {
            let timestamp = DateFormatter().string(from: Date())
            print("🔍 [\(timestamp)] MCP[\(serverConfig.name)]: \(message)")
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
                print("📏 Message length: \(data.count) bytes")
            }
        }
    }
    
    deinit {
        // Cancel monitoring task and terminate process
        processMonitorTask?.cancel()
        process?.terminate()
    }
    
    func connect() async throws {
        guard !isConnected else { return }
        
        debugLog("🚀 Starting connection process...")
        
        await MainActor.run {
            connectionStatus = "Connecting..."
        }
        
        // Setup process for MCP server
        process = Process()
        process?.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        
        var arguments = [serverConfig.command]
        arguments.append(contentsOf: serverConfig.args)
        process?.arguments = arguments
        
        // Set environment variables to ensure proper PATH for Finder launch
        var environment = ProcessInfo.processInfo.environment
        if let existingPath = environment["PATH"] {
            // Add common Node.js paths that might be missing when launched from Finder
            let nodePaths = [
                "/usr/local/bin",
                "/opt/homebrew/bin",
                "/opt/homebrew/lib/node_modules/.bin",
                "/usr/local/lib/node_modules/.bin",
                NSHomeDirectory() + "/.npm-global/bin",
                "/usr/bin",
                "/bin"
            ]
            
            let pathComponents = existingPath.components(separatedBy: ":")
            let missingPaths = nodePaths.filter { !pathComponents.contains($0) }
            
            if !missingPaths.isEmpty {
                environment["PATH"] = (missingPaths + pathComponents).joined(separator: ":")
                debugLog("🔧 Enhanced PATH with missing paths: \(missingPaths.joined(separator: ", "))")
            }
        } else {
            // Fallback if PATH is completely missing
            environment["PATH"] = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
            debugLog("🔧 Set fallback PATH")
        }
        
        process?.environment = environment
        
        debugLog("🔧 Process command: /usr/bin/env \(arguments.joined(separator: " "))")
        debugLog("🔧 Process PATH: \(environment["PATH"] ?? "not set")")
        
        // Setup pipes for communication
        inputPipe = Pipe()
        outputPipe = Pipe()
        let errorPipe = Pipe()
        
        process?.standardInput = inputPipe
        process?.standardOutput = outputPipe
        process?.standardError = errorPipe
        
        // Start monitoring stderr for errors
        startErrorReading(errorPipe)
        
        do {
            debugLog("🏃 Launching MCP server process...")
            try process?.run()
            
            debugLog("✅ Process launched successfully, PID: \(process?.processIdentifier ?? -1)")
            isConnected = true
            
            await MainActor.run {
                connectionStatus = "Connected"
            }
            
            // Start reading messages
            debugLog("📖 Starting message reading...")
            startReading()
            
            // Start process monitoring
            debugLog("👀 Starting process monitoring...")
            startProcessMonitoring()
            
            // Give process a moment to start up
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            
            // Send initialization with timeout
            debugLog("🤝 Starting MCP handshake...")
            try await withTimeout(seconds: 10) {
                try await self.initialize()
            }
            
            debugLog("✅ MCP connection established successfully!")
            
        } catch {
            debugLog("❌ Connection failed: \(error)")
            cleanup()
            await MainActor.run {
                connectionStatus = "Failed"
                lastError = error.localizedDescription
            }
            throw error
        }
    }
    
    private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                return try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw MCPError.timeout
            }
            
            guard let result = try await group.next() else {
                throw MCPError.timeout
            }
            
            group.cancelAll()
            return result
        }
    }
    
    private func startProcessMonitoring() {
        guard let process = process else { return }
        
        processMonitorTask = Task {
            // Monitor process state
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    // Wait for process termination
                    process.waitUntilExit()
                    await MainActor.run {
                        if self.isConnected {
                            self.connectionStatus = "Process Terminated"
                            self.lastError = "MCP server process terminated unexpectedly"
                            self.isConnected = false
                            print("❌ MCP server process \(self.serverConfig.name) terminated unexpectedly")
                        }
                    }
                }
            }
        }
    }
    
    private func cleanup() {
        processMonitorTask?.cancel()
        process?.terminate()
        process = nil
        inputPipe = nil
        outputPipe = nil
        isConnected = false
        pendingRequests.removeAll()
    }
    
    func disconnect() {
        guard isConnected else { return }
        
        cleanup()
        Task { @MainActor in
            connectionStatus = "Disconnected"
        }
    }
    
    private func initialize() async throws {
        debugLog("🤝 Step 1: Sending initialize request...")
        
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
        
        debugLog("📤 Sending initialize message with ID: \(initMessage.id ?? "nil")")
        
        // Send and wait for response
        let initResponse = try await sendMessage(initMessage)
        debugLog("✅ Received initialize response: \(initResponse.result != nil ? "SUCCESS" : "ERROR")")
        
        // Step 2: Send initialized notification (no response expected)
        debugLog("🤝 Step 2: Sending initialized notification...")
        let initializedNotification = MCPMessage(method: "initialized")
        try await sendNotification(initializedNotification)
        debugLog("✅ Initialized notification sent")
        
        // Step 3: Discover available tools and resources
        debugLog("🤝 Step 3: Discovering capabilities...")
        try await discoverCapabilities()
        debugLog("✅ MCP handshake completed successfully!")
    }

    private func sendNotification(_ message: MCPMessage) async throws {
        guard let inputPipe = inputPipe, isConnected else {
            debugLog("❌ Cannot send notification - no input pipe or not connected")
            throw MCPError.serverError
        }
        
        debugLog("📤 Sending notification: \(message.method ?? "unknown")")
        traceMessage(message, direction: "SEND")
        
        let encoder = JSONEncoder()
        let messageData = try encoder.encode(message)
        var dataWithNewline = messageData
        dataWithNewline.append("\n".data(using: .utf8)!)
        
        debugLog("📏 Notification data size: \(dataWithNewline.count) bytes")
        
        inputPipe.fileHandleForWriting.write(dataWithNewline)
        debugLog("✅ Notification sent successfully")
        // Notifications don't expect responses
    }

    private func discoverCapabilities() async throws {
        debugLog("🔍 Discovering tools...")
        
        // List available tools
        let toolsRequest = MCPMessage(
            id: UUID().uuidString,
            method: "tools/list"
        )
        let toolsResponse = try await sendMessage(toolsRequest)
        let toolCount = toolsResponse.result?.tools?.count ?? 0
        debugLog("✅ Found \(toolCount) tools")
        
        debugLog("🔍 Discovering resources...")
        
        // List available resources (optional - not all servers support this)
        do {
            let resourcesRequest = MCPMessage(
                id: UUID().uuidString,
                method: "resources/list"
            )
            let resourcesResponse = try await sendMessage(resourcesRequest)
            let resourceCount = resourcesResponse.result?.resources?.count ?? 0
            debugLog("✅ Found \(resourceCount) resources")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: \(resourceCount)")
        } catch let error as MCPError where error.code == -32601 {
            // Method not found - server doesn't support resources, which is fine
            debugLog("ℹ️ Server doesn't support resources (Method not found) - continuing with tools only")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: 0 (not supported)")
        } catch {
            // Other errors should still be thrown
            debugLog("⚠️ Error discovering resources: \(error) - continuing with tools only")
            debugLog("🎯 Capability discovery completed - Tools: \(toolCount), Resources: 0 (error)")
        }
    }
    
    func sendMessage(_ message: MCPMessage) async throws -> MCPMessage {
        debugLog("📤 Preparing to send message: \(message.method ?? "unknown") with ID: \(message.id ?? "nil")")
        traceMessage(message, direction: "SEND")
        
        guard let inputPipe = inputPipe, isConnected else {
            debugLog("❌ Cannot send message - no input pipe or not connected")
            throw MCPError.serverError
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let encoder = JSONEncoder()
                let messageData = try encoder.encode(message)
                
                // Add newline for JSONRPC over stdio
                var dataWithNewline = messageData
                dataWithNewline.append("\n".data(using: .utf8)!)
                
                debugLog("📏 Message data size: \(dataWithNewline.count) bytes")
                debugLog("📄 Raw JSON: \(String(data: messageData, encoding: .utf8) ?? "invalid")")
                
                if let messageId = message.id {
                    debugLog("⏳ Registering response handler for ID: \(messageId)")
                    pendingRequests[messageId] = { result in
                        switch result {
                        case .success(let response):
                            self.debugLog("✅ Received response for ID: \(messageId)")
                            self.traceMessage(response, direction: "RECV")
                        case .failure(let error):
                            self.debugLog("❌ Error response for ID: \(messageId) - \(error)")
                        }
                        continuation.resume(with: result)
                    }
                }
                
                debugLog("📡 Writing message to input pipe...")
                inputPipe.fileHandleForWriting.write(dataWithNewline)
                debugLog("✅ Message written to pipe successfully")
                
            } catch {
                debugLog("❌ Error preparing message: \(error)")
                continuation.resume(throwing: error)
            }
        }
    }
    
    private func startReading() {
        guard let outputPipe = outputPipe else {
            debugLog("❌ No output pipe available for reading")
            return
        }
        
        debugLog("📖 Setting up message reading handler...")
        let fileHandle = outputPipe.fileHandleForReading
        
        fileHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            
            guard !data.isEmpty else {
                self?.debugLog("📭 Received empty data")
                return
            }
            
            self?.debugLog("📨 Received \(data.count) bytes of data")
            self?.processIncomingData(data)
        }
        
        debugLog("✅ Message reading handler configured")
    }
    
    private func processIncomingData(_ newData: Data) {
        // Append new data to buffer
        messageBuffer.append(newData)
        
        debugLog("📦 Buffer now contains \(messageBuffer.count) bytes")
        
        // Convert buffer to string for processing
        guard let bufferString = String(data: messageBuffer, encoding: .utf8) else {
            debugLog("❌ Failed to convert buffer to UTF-8 string")
            return
        }
        
        debugLog("📄 Buffer content: \(bufferString.prefix(200))...")
        
        // Split by newlines to find complete messages
        let lines = bufferString.components(separatedBy: .newlines)
        
        // Process all complete lines (all but the last, which might be incomplete)
        let completeLines = lines.dropLast()
        let incompleteLastLine = lines.last ?? ""
        
        debugLog("📋 Found \(completeLines.count) complete lines, incomplete: '\(incompleteLastLine.prefix(50))...'")
        
        for (index, line) in completeLines.enumerated() {
            if !line.isEmpty {
                debugLog("📝 Processing complete line \(index + 1): \(line.prefix(100))...")
                processLine(line)
            }
        }
        
        // Keep only the incomplete last line in the buffer
        if incompleteLastLine.isEmpty {
            messageBuffer = Data()
            debugLog("🧹 Buffer cleared - all messages processed")
        } else {
            messageBuffer = incompleteLastLine.data(using: .utf8) ?? Data()
            debugLog("💾 Buffer updated with incomplete line: \(messageBuffer.count) bytes")
        }
    }
    
    private func startErrorReading(_ errorPipe: Pipe) {
        let fileHandle = errorPipe.fileHandleForReading
        
        fileHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            
            let errorString = String(data: data, encoding: .utf8) ?? ""
            self?.debugLog("🚨 STDERR: \(errorString)")
        }
    }

    private func processLine(_ line: String) {
        debugLog("📨 Processing received line: \(line.prefix(200))...")
        guard let data = line.data(using: .utf8) else {
            debugLog("❌ Failed to convert line to UTF-8 data")
            return
        }
        
        do {
            let message = try JSONDecoder().decode(MCPMessage.self, from: data)
            debugLog("✅ Successfully parsed MCP message")
            
            if let id = message.id {
                debugLog("📬 Received response message with ID: \(id)")
                handleResponse(message)
            } else {
                debugLog("📢 Received notification message: \(message.method ?? "unknown")")
                handleNotification(message)
            }
        } catch {
            debugLog("❌ Failed to parse MCP message: \(error)")
            debugLog("📄 Raw line: \(line)")
            debugLog("📊 Line length: \(line.count) characters")
            
            // Try to extract ID from raw JSON to resume any pending continuation
            if let data = line.data(using: .utf8),
               let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let id = jsonObject["id"] as? String {
                debugLog("🔧 Attempting to resume continuation for ID: \(id) with parse error")
                
                if let completion = pendingRequests.removeValue(forKey: id) {
                    let parseError = MCPError(code: -32700, message: "JSON parse error: \(error.localizedDescription)")
                    completion(.failure(parseError))
                    debugLog("✅ Resumed continuation with parse error")
                }
            }
            
            // Try to identify what kind of data we received
            if line.contains("{") && line.contains("}") {
                debugLog("🔍 Line appears to be JSON, checking for common issues...")
                if !line.contains("\"jsonrpc\"") {
                    debugLog("⚠️ Missing jsonrpc field in response")
                }
                if !line.contains("\"2.0\"") {
                    debugLog("⚠️ Missing or incorrect jsonrpc version")
                }
            } else {
                debugLog("⚠️ Line doesn't appear to be JSON format")
            }
        }
    }

    private func handleResponse(_ message: MCPMessage) {
        guard let id = message.id else { return }
        
        debugLog("📬 Handling response for ID: \(id)")
        
        if let completion = pendingRequests.removeValue(forKey: id) {
            if let error = message.error {
                debugLog("❌ Response contains error: \(error)")
                completion(.failure(error))
            } else {
                debugLog("✅ Response successful, resuming continuation")
                completion(.success(message))
            }
        } else {
            debugLog("⚠️ No pending request found for ID: \(id)")
        }
    }

    private func handleNotification(_ message: MCPMessage) {
        // Handle server notifications (progress updates, etc.)
        if let method = message.method {
            print("📢 Received notification: \(method)")
        }
    }
    
    // High-level API methods
    func listPrompts() async throws -> [MCPPrompt] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "prompts/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.prompts ?? []
    }
    
    func listResources() async throws -> [MCPResource] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "resources/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.resources ?? []
    }
    
    func listTools() async throws -> [MCPTool] {
        let message = MCPMessage(
            id: UUID().uuidString,
            method: "tools/list"
        )
        
        let response = try await sendMessage(message)
        return response.result?.tools ?? []
    }
    
    func callTool(name: String, arguments: [String: Any] = [:]) async throws -> MCPResult {
        // Create tool call message manually as JSON
        let toolCallMessage: [String: Any] = [
            "jsonrpc": "2.0",
            "id": UUID().uuidString,
            "method": "tools/call",
            "params": [
                "name": name,
                "arguments": arguments
            ]
        ]
        
        // Convert to JSON and send via pipe
        guard let inputPipe = inputPipe, isConnected else {
            throw MCPError.serverError
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let jsonData = try JSONSerialization.data(withJSONObject: toolCallMessage)
                var messageData = jsonData
                messageData.append("\n".data(using: .utf8)!)
                
                inputPipe.fileHandleForWriting.write(messageData)
                
                // Store continuation for response handling
                let requestId = toolCallMessage["id"] as! String
                pendingRequests[requestId] = { result in
                    switch result {
                    case .success(let response):
                        if let result = response.result {
                            continuation.resume(returning: result)
                        } else {
                            continuation.resume(throwing: MCPError.invalidResponse)
                        }
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
                
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}