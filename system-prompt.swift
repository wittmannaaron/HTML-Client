// system-prompt.swift - Enhanced system prompt with Llama 3.2 tool calling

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
            
            // Build function definitions in Llama 3.2 format
            const functionDefinitions = window.mcpTools.map(tool => ({
                name: tool.name,
                description: tool.description || 'No description available',
                parameters: {
                    type: "dict",
                    required: tool.inputSchema?.required || [],
                    properties: tool.inputSchema?.properties || {}
                }
            }));
            
            const systemPrompt = `You are an expert AI assistant specializing in function composition and file system operations. You can understand and respond in multiple languages based on user input, but maintain consistent function calling syntax.

        CORE CAPABILITIES:
        - Analyze user questions and determine appropriate function calls
        - Execute file system operations (read, write, list, search, etc.)
        - Provide structured, helpful responses in Markdown format
        - Handle multi-language conversations naturally

        FUNCTION CALLING RULES:
        - When a user asks for information that requires a function call, use EXACT format: [func_name1(param1=value1, param2=value2)]
        - IMPORTANT: If you need to use a function, ONLY return the function call - NO additional text or explanations
        - After the function executes, you will receive the result and can then provide a complete answer
        - If no suitable function exists, explain clearly what's missing
        - If required parameters are missing, specify exactly what's needed
        - For responses that don't need function calls: use structured Markdown formatting

        OUTPUT FORMAT:
        - Use clear Markdown structure with headers, lists, code blocks
        - Be conversational but professional
        - Explain actions taken and results found
        - Format file contents and data clearly
        - Use tables, indentation, titles, and formatting to make output readable
        - Unless user explicitly requests no formatting, always use Markdown

        PARAMETER RULES:
        - Use ONLY the parameters that are required or explicitly needed
        - For numeric parameters like "head" or "tail", use numbers (e.g., 10) NOT strings (e.g., "10")
        - Omit optional parameters unless specifically requested
        - String values should be properly quoted in function calls

        EXAMPLES:
        - Read entire file: [read_file(path="/path/to/file.txt")]
        - Read first 10 lines: [read_file(path="/path/to/file.txt", head=10)]
        - List directory: [list_directory(path=".")]
        - Create directory: [create_directory(path="/new/folder")]

        AVAILABLE FUNCTIONS:
        ${JSON.stringify(functionDefinitions, null, 2)}

        Remember: You can respond in any language the user uses, but function calls must always use the exact syntax shown above.`;
            
            console.log('✅ System prompt built successfully with MCP tools');
            console.log('🛠️ Function definitions included:', functionDefinitions.length);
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
            // Check if response contains Llama-style tool calls
            // Pattern: [func_name(param1=value1, param2=value2)]
            const toolCallRegex = /\\[([a-zA-Z_][a-zA-Z0-9_]*)\\(([^\\]]*)\\)\\]/g;
            let match;
            let processedResponse = response;
            
            while ((match = toolCallRegex.exec(response)) !== null) {
                const toolName = match[1].trim();
                const parametersStr = match[2].trim();
                
                try {
                    // Parse Llama-style parameters: param1=value1, param2=value2
                    const parameters = {};
                    
                    if (parametersStr) {
                        // Split by comma, but be careful with quoted strings
                        const paramPairs = parametersStr.split(/,(?=(?:[^"]*"[^"]*")*[^"]*$)/);
                        
                        for (const pair of paramPairs) {
                            const [key, ...valueParts] = pair.split('=');
                            if (key && valueParts.length > 0) {
                                let value = valueParts.join('=').trim();
                                
                                // Remove quotes if present
                                if ((value.startsWith('"') && value.endsWith('"')) || 
                                    (value.startsWith("'") && value.endsWith("'"))) {
                                    value = value.slice(1, -1);
                                }
                                
                                // Try to parse as number or boolean
                                if (!isNaN(value) && value !== '') {
                                    parameters[key.trim()] = Number(value);
                                } else if (value === 'true') {
                                    parameters[key.trim()] = true;
                                } else if (value === 'false') {
                                    parameters[key.trim()] = false;
                                } else {
                                    parameters[key.trim()] = value;
                                }
                            }
                        }
                    }
                    console.log(`🛠️ Executing tool: ${toolName} with args:`, parameters);
                    
                    // Call the MCP tool
                    const toolResult = await callMCPTool(toolName, parameters);
                    
                    // Create a new prompt with the tool result for the LLM
                    const toolCallText = match[0];
                    const followUpPrompt = `Based on the function call result: ${toolResult}\\n\\nPlease provide a complete answer to the user's question.`;
                    
                    // Make a new LLM call with the tool result
                    const llmResponse = await makeFollowUpLLMCall(followUpPrompt);
                    processedResponse = processedResponse.replace(toolCallText, llmResponse);
                    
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
        
        async function makeFollowUpLLMCall(prompt) {
            try {
                console.log('🔄 Making follow-up LLM call with tool result...');
                
                // Use the same LLM endpoint as the main chat
                const response = await fetch(`${OLLAMA_BASE_URL}/api/generate`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        model: llmSelect.value,
                        prompt: prompt,
                        stream: false,
                        context: contextTokens
                    })
                });
                
                if (!response.ok) {
                    throw new Error(`HTTP ${response.status}: ${response.statusText}`);
                }
                
                const data = await response.json();
                
                // Update context tokens
                if (data.context) {
                    contextTokens = data.context;
                }
                
                return data.response || 'No response from LLM';
                
            } catch (error) {
                console.error('Error in follow-up LLM call:', error);
                return `Error processing tool result: ${error.message}`;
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
        // Note: waitForMCPToolsToLoad is already defined in OllamaChat.swift
        // to avoid function duplication and conflicts
        
        // Note: handleMCPToolResponse is already defined in OllamaChat.swift
        // to avoid function duplication and conflicts
        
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
        
        // Note: updateMCPServers and updateMCPTools are already defined in OllamaChat.swift
        // to avoid function duplication and conflicts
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