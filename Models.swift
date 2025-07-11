// Models.swift - MCP data models

import Foundation

// MARK: - MCP Data Models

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