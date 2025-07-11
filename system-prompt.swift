#!/usr/bin/env swift

import Foundation

// MARK: - System Prompt Builder (JavaScript Code for HTML Embedding)

class SystemPromptBuilder {
    
    // This returns JavaScript code that will be embedded in the HTML
    static func getSystemPromptJavaScript() -> String {
        return """
        function buildSystemPromptWithMCPTools() {
            console.log('🔧 Building system prompt with MCP tools...');
            console.log('🔧 window.mcpTools:', window.mcpTools);
            console.log('🔧 window.mcpToolsLoaded:', window.mcpToolsLoaded);
            
            if (!window.mcpTools || window.mcpTools.length === 0) {
                console.log('⚠️ No MCP tools available for system prompt');
                return null;
            }
            
            console.log(`✅ Building system prompt with ${window.mcpTools.length} MCP tools`);
            
            let systemPrompt = `You are a helpful AI assistant with access to filesystem tools. You can read, write, and manage files and directories to help users with their tasks.

CRITICAL: When you need to use a tool, you MUST use this EXACT format (all on one line, no line breaks):

<tool_call><tool_name>TOOL_NAME</tool_name><arguments>{"param1": "value1", "param2": "value2"}</arguments></tool_call>

PARAMETER RULES:
- Use ONLY the parameters that are required or explicitly needed
- For numeric parameters like "head" or "tail", use numbers (e.g., 10) NOT strings (e.g., "10")
- Omit optional parameters unless specifically requested
- For read_file: only include "path" parameter unless head/tail limits are needed

EXAMPLES:
- Read entire file: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "/path/to/file.txt"}</arguments></tool_call>
- Read first 10 lines: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "/path/to/file.txt", "head": 10}</arguments></tool_call>
- List directory: <tool_call><tool_name>list_directory</tool_name><arguments>{"path": "."}</arguments></tool_call>

DO NOT output the tool name and JSON separately. DO NOT use line breaks inside the tool_call tags.

Available filesystem tools:
`;
            
            for (const tool of window.mcpTools) {
                const toolDescription = `- **${tool.name}**: ${tool.description || 'No description available'}`;
                systemPrompt += `\\n${toolDescription}`;
                console.log(`🛠️ Added tool to system prompt: ${tool.name} from ${tool.server}`);
            }
            
            systemPrompt += `

IMPORTANT RULES:
- Be conversational and helpful in all responses
- When users ask about files or directories, use the tools to help them
- Use the EXACT XML format shown above - no line breaks inside tool_call tags
- After using a tool, explain what you found in a natural way
- For general questions not involving files, respond normally without tools

Examples:
- User: "read file test.txt" → You: <tool_call><tool_name>read_file</tool_name><arguments>{"path": "test.txt"}</arguments></tool_call>
- User: "list files in this directory" → You: <tool_call><tool_name>list_directory</tool_name><arguments>{"path": "."}</arguments></tool_call>
- User: "what's the weather?" → You: I don't have access to weather information, but I can help you with file operations.

REMEMBER: Always use the complete XML format on a single line when calling tools!`;
            
            console.log('✅ System prompt built successfully with MCP tools');
            return systemPrompt;
        }
        """
    }
}

// MARK: - Tool Call Processor (JavaScript Code for HTML Embedding)

class ToolCallProcessor {
    
    // This returns JavaScript code that will be embedded in the HTML
    static func getToolCallProcessorJavaScript() -> String {
        return """
        async function processPotentialToolCalls(response) {
            // Check if response contains tool calls
            const toolCallRegex = /<tool_call>\\s*<tool_name>(.*?)<\\/tool_name>\\s*<arguments>(.*?)<\\/arguments>\\s*<\\/tool_call>/gs;
            let match;
            let processedResponse = response;
            
            while ((match = toolCallRegex.exec(response)) !== null) {
                const toolName = match[1].trim();
                const argumentsStr = match[2].trim();
                
                try {
                    const arguments = JSON.parse(argumentsStr);
                    console.log(`🛠️ Executing tool: ${toolName} with args:`, arguments);
                    
                    // Call the MCP tool
                    const toolResult = await callMCPTool(toolName, arguments);
                    
                    // Replace the tool call with the result
                    const toolCallText = match[0];
                    const resultText = `\\n\\n**Tool Result (${toolName}):**\\n${toolResult}\\n`;
                    processedResponse = processedResponse.replace(toolCallText, resultText);
                    
                } catch (error) {
                    console.error(`❌ Error executing tool ${toolName}:`, error);
                    const toolCallText = match[0];
                    const errorText = `\\n\\n**Tool Error (${toolName}):** ${error.message}\\n`;
                    processedResponse = processedResponse.replace(toolCallText, errorText);
                }
            }
            
            return processedResponse;
        }
        
        async function callMCPTool(toolName, arguments) {
            try {
                // Create unique request ID
                const requestId = 'tool_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9);
                
                // Send tool call through Swift MCP bridge
                const toolCallMessage = {
                    requestId: requestId,
                    toolName: toolName,
                    arguments: arguments
                };
                
                // This will call the Swift handleCallMCPTool method
                window.webkit.messageHandlers.callMCPTool.postMessage(toolCallMessage);
                
                // Return a promise that resolves when handleMCPToolResponse is called
                return new Promise((resolve, reject) => {
                    // Store callback with unique ID
                    if (!window.mcpToolCallbacks) {
                        window.mcpToolCallbacks = {};
                    }
                    window.mcpToolCallbacks[requestId] = { resolve, reject };
                    
                    // Timeout after 30 seconds for tool calls
                    setTimeout(() => {
                        if (window.mcpToolCallbacks[requestId]) {
                            delete window.mcpToolCallbacks[requestId];
                            reject(new Error('MCP tool call timeout'));
                        }
                    }, 30000);
                });
            } catch (error) {
                console.error('Error calling MCP tool:', error);
                throw error;
            }
        }
        """
    }
}

// MARK: - MCP Integration Utilities (JavaScript Code for HTML Embedding)

class MCPIntegrationUtilities {
    
    // This returns JavaScript code that will be embedded in the HTML
    static func getMCPIntegrationJavaScript() -> String {
        return """
        // Function to wait for MCP tools to be loaded
        async function waitForMCPToolsToLoad(maxWaitTime = 5000) {
            const startTime = Date.now();
            
            while (!window.mcpToolsLoaded && (Date.now() - startTime) < maxWaitTime) {
                console.log('⏳ Waiting for MCP tools to load...');
                await new Promise(resolve => setTimeout(resolve, 100)); // Wait 100ms
            }
            
            if (!window.mcpToolsLoaded) {
                console.log('⚠️ MCP tools loading timeout - proceeding without MCP tools');
                window.mcpTools = window.mcpTools || [];
            } else {
                console.log('✅ MCP tools loaded successfully');
            }
        }
        
        // Called by Swift when MCP tool response is received
        window.handleMCPToolResponse = function(requestId, result, error) {
            if (window.mcpToolCallbacks && window.mcpToolCallbacks[requestId]) {
                const callback = window.mcpToolCallbacks[requestId];
                delete window.mcpToolCallbacks[requestId];
                
                if (error) {
                    callback.reject(new Error(error));
                } else {
                    callback.resolve(result);
                }
            } else {
                console.log('No callback found for MCP tool request:', requestId);
            }
        };
        
        // Called by Swift when MCP response is received
        window.handleMCPResponse = function(requestId, response) {
            if (window.mcpResponseCallbacks && window.mcpResponseCallbacks[requestId]) {
                const callback = window.mcpResponseCallbacks[requestId];
                delete window.mcpResponseCallbacks[requestId];
                callback.resolve(response);
            } else {
                console.log('No callback found for MCP request:', requestId);
            }
        };
        
        // Called by Swift to update MCP server status
        window.updateMCPServers = function(servers) {
            console.log('MCP Servers updated:', servers);
            window.mcpServers = servers;
            
            // Update UI to show MCP server status
            const connectedServers = servers.filter(s => s.connected);
            if (connectedServers.length > 0) {
                appendMessage('System', `🔗 MCP: ${connectedServers.length} server(s) connected (${connectedServers.map(s => s.name).join(', ')})`);
            }
        };
        
        // Called by Swift to update available MCP tools
        window.updateMCPTools = function(tools) {
            console.log('MCP Tools updated:', tools);
            window.mcpTools = tools;
            window.mcpToolsLoaded = true; // Mark as loaded
            
            if (tools.length > 0) {
                appendMessage('System', `🛠️ MCP: ${tools.length} tool(s) available from connected servers`);
                console.log('✅ MCP tools now available for system prompt integration');
            } else {
                console.log('ℹ️ No MCP tools available, but loading complete');
            }
        };
        """
    }
}

// MARK: - Message Processing (JavaScript Code for HTML Embedding)

class MessageProcessor {
    
    // This returns JavaScript code that will be embedded in the HTML
    static func getMessageProcessorJavaScript() -> String {
        return """
        async function sendViaDirectOllama(message, model) {
            // Wait for MCP tools to be loaded before building system prompt
            await waitForMCPToolsToLoad();
            
            // Build system prompt with available MCP tools
            let systemPrompt = buildSystemPromptWithMCPTools();
            let fullPrompt = systemPrompt ? `${systemPrompt}\\n\\nUser: ${message}` : message;
            
            // Debug: Log the system prompt to verify MCP tools are included
            if (systemPrompt) {
                console.log('🛠️ System prompt with MCP tools:', systemPrompt.substring(0, 200) + '...');
            } else {
                console.log('⚠️ No MCP tools available for system prompt');
            }
            
            const response = await fetch(`${OLLAMA_BASE_URL}/api/generate`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    model: model,
                    prompt: fullPrompt,
                    stream: false,
                    context: contextTokens
                })
            });
            
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}: ${response.statusText}`);
            }
            
            const data = await response.json();
            let botResponse = data.response || 'Keine Antwort erhalten.';
            
            // Check if the response contains tool calls
            botResponse = await processPotentialToolCalls(botResponse);
            
            appendMessage('Bot', botResponse);
            
            if (data.context) {
                contextTokens = data.context;
            }
            
            updateStatusIndicator(true);
        }
        
        async function sendMessage() {
            const message = userInput.value.trim();
            if (!message) {
                appendMessage('System', '⚠️ Bitte geben Sie eine Nachricht ein.');
                return;
            }
            
            // Check if LLM is selected, if not, show available models
            if (!llmSelect.value) {
                appendMessage('System', '⚠️ Bitte wählen Sie zuerst ein LLM aus der Liste aus.');
                // Try to load models if not already loaded
                if (llmSelect.options.length <= 1) {
                    appendMessage('System', '🔄 Lade verfügbare LLM-Modelle...');
                    await loadLLMs();
                }
                return;
            }
            
            appendMessage('User', message);
            userInput.value = '';
            sendBtn.disabled = true;
            sendBtn.textContent = '⏳ Sende...';
            
            try {
                // Always try direct Ollama with MCP tools integrated
                await sendViaDirectOllama(message, llmSelect.value);
            } catch (error) {
                appendMessage('System', `❌ Fehler: ${error.message}`);
                updateStatusIndicator(false);
            } finally {
                sendBtn.disabled = false;
                sendBtn.textContent = '📤 Senden';
            }
        }
        """
    }
}