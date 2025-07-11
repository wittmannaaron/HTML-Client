#!/usr/bin/env swift

import Cocoa
import WebKit
import Foundation

// MARK: - Models Module

// Simplified MCP Message structure for easier JSON handling
struct MCPMessage: Codable {
    let jsonrpc: String = "2.0"
    let id: String?
    let method: String?
    let params: MCPParams?
    let result: MCPResult?
    let error: MCPError?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, method, params, result, error
    }

    init(id: String? = nil, method: String, params: MCPParams? = nil) {
        self.id = id
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }

    init(id: String, result: MCPResult) {
        self.id = id
        self.method = nil
        self.params = nil
        self.result = result
        self.error = nil
    }

    init(id: String?, error: MCPError) {
        self.id = id
        self.method = nil
        self.params = nil
        self.result = nil
        self.error = error
    }
    
    // For notifications (no id)
    init(method: String, params: MCPParams? = nil) {
        self.id = nil
        self.method = method
        self.params = params
        self.result = nil
        self.error = nil
    }
}

// Flexible parameter structure
struct MCPParams: Codable {
    var protocolVersion: String?
    var capabilities: MCPCapabilities?
    var clientInfo: MCPClientInfo?
    
    // Generic storage for other parameters
    private var storage: [String: String] = [:]
    
    enum CodingKeys: CodingKey {
        case protocolVersion, capabilities, clientInfo
        case custom(String)
        
        var stringValue: String {
            switch self {
            case .protocolVersion: return "protocolVersion"
            case .capabilities: return "capabilities"
            case .clientInfo: return "clientInfo"
            case .custom(let key): return key
            }
        }
        
        init?(stringValue: String) {
            switch stringValue {
            case "protocolVersion": self = .protocolVersion
            case "capabilities": self = .capabilities
            case "clientInfo": self = .clientInfo
            default: self = .custom(stringValue)
            }
        }
        
        var intValue: Int? { nil }
        init?(intValue: Int) { nil }
    }
    
    init() {}
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        protocolVersion = try container.decodeIfPresent(String.self, forKey: .protocolVersion)
        capabilities = try container.decodeIfPresent(MCPCapabilities.self, forKey: .capabilities)
        clientInfo = try container.decodeIfPresent(MCPClientInfo.self, forKey: .clientInfo)
        
        // Store any other keys
        for key in container.allKeys {
            if case .custom(let keyName) = key {
                storage[keyName] = try container.decodeIfPresent(String.self, forKey: key) ?? ""
            }
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(protocolVersion, forKey: .protocolVersion)
        try container.encodeIfPresent(capabilities, forKey: .capabilities)
        try container.encodeIfPresent(clientInfo, forKey: .clientInfo)
        
        for (key, value) in storage {
            try container.encode(value, forKey: .custom(key))
        }
    }
}

struct MCPCapabilities: Codable {
    let prompts: MCPCapabilityInfo?
    let resources: MCPCapabilityInfo?
    let tools: MCPCapabilityInfo?
    
    init(prompts: MCPCapabilityInfo? = nil, resources: MCPCapabilityInfo? = nil, tools: MCPCapabilityInfo? = nil) {
        self.prompts = prompts
        self.resources = resources
        self.tools = tools
    }
}

// Flexible capability info that can handle both arrays and objects
struct MCPCapabilityInfo: Codable {
    // This can be empty for basic capabilities
    init() {}
    
    init(from decoder: Decoder) throws {
        // Accept both array and object formats
        let container = try decoder.singleValueContainer()
        if let _ = try? container.decode([String].self) {
            // Array format - ignore for now
        } else {
            // Try to decode as a generic dictionary structure
            // Since we can't decode [String: Any] directly, we'll just ignore the content
            // and let the decoder handle whatever structure is there
            _ = try? container.decode([String: String].self)
        }
        // We don't need to store the actual values, just parse successfully
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([String: String]()) // Empty object
    }
}

struct MCPClientInfo: Codable {
    let name: String
    let version: String
}

struct MCPContent: Codable {
    let type: String
    let text: String?
    let data: String?
}

struct MCPResult: Codable {
    let protocolVersion: String?
    let capabilities: MCPCapabilities?
    let serverInfo: MCPServerInfo?
    let prompts: [MCPPrompt]?
    let resources: [MCPResource]?
    let tools: [MCPTool]?
    let content: [MCPContent]?
    
    enum CodingKeys: String, CodingKey {
        case protocolVersion, capabilities, serverInfo, prompts, resources, tools, content
    }
}

struct MCPServerInfo: Codable {
    let name: String
    let version: String
}

struct MCPPrompt: Codable {
    let name: String
    let description: String?
}

struct MCPResource: Codable {
    let uri: String
    let name: String
    let description: String?
    let mimeType: String?
}

struct MCPTool: Codable {
    let name: String
    let description: String?
    let inputSchema: AnyCodable?
    
    enum CodingKeys: String, CodingKey {
        case name, description, inputSchema
    }
}

// Helper struct to handle any JSON structure
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let intValue = try? container.decode(Int.self) {
            value = intValue
        } else if let doubleValue = try? container.decode(Double.self) {
            value = doubleValue
        } else if let stringValue = try? container.decode(String.self) {
            value = stringValue
        } else if let boolValue = try? container.decode(Bool.self) {
            value = boolValue
        } else if let arrayValue = try? container.decode([AnyCodable].self) {
            value = arrayValue.map { $0.value }
        } else if let dictValue = try? container.decode([String: AnyCodable].self) {
            value = dictValue.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let intValue as Int:
            try container.encode(intValue)
        case let doubleValue as Double:
            try container.encode(doubleValue)
        case let stringValue as String:
            try container.encode(stringValue)
        case let boolValue as Bool:
            try container.encode(boolValue)
        case let arrayValue as [Any]:
            let codableArray = arrayValue.map { AnyCodable($0) }
            try container.encode(codableArray)
        case let dictValue as [String: Any]:
            let codableDict = dictValue.mapValues { AnyCodable($0) }
            try container.encode(codableDict)
        default:
            try container.encodeNil()
        }
    }
}

struct MCPError: Codable, Error {
    let code: Int
    let message: String
    let data: String?
    
    // Standard MCP error codes
    static let parseError = MCPError(code: -32700, message: "Parse error")
    static let invalidRequest = MCPError(code: -32600, message: "Invalid Request")
    static let methodNotFound = MCPError(code: -32601, message: "Method not found")
    static let invalidParams = MCPError(code: -32602, message: "Invalid params")
    static let internalError = MCPError(code: -32603, message: "Internal error")
    static let serverError = MCPError(code: -32000, message: "Server error")
    static let timeout = MCPError(code: -32001, message: "Connection timeout")
    static let invalidResponse = MCPError(code: -32002, message: "Invalid response")
    
    init(code: Int, message: String, data: String? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }
}

struct MCPServerConfig: Codable, Identifiable {
    var id = UUID()
    var name: String
    var command: String
    var args: [String]
    var enabled: Bool = true
    var capabilities: [String] = ["text"]
    
    enum CodingKeys: String, CodingKey {
        case name, command, args, enabled, capabilities
    }
}

struct MCPToolInfo {
    let name: String
    let description: String?
    let server: String?
}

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
        
        debugLog("🔧 Process command: /usr/bin/env \(arguments.joined(separator: " "))")
        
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
                            self.traceMessage(