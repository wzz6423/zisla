import Foundation
import ZislaCore

/// Native tool exchanges belong to one turn. Only the final answer enters the next turn's history.
public struct AIChatTools: Sendable {
    public enum Name: String, CaseIterable, Sendable, Codable {
        case currentTime = "current_time"
        case searchSettings = "search_settings"
        case updateTasks = "update_tasks"
        case createNote = "create_note"
        case operateMac = "operate_mac"
        case updateMemory = "update_memory"
        case manageMemory = "manage_memory"
        case createBot = "create_bot"
        case listBots = "list_bots"
        case updateBot = "update_bot"
        case messageBot = "message_bot"
        case manageSkills = "manage_skills"

        private var description: String {
            switch self {
            case .currentTime: "Read the current date and time. Input is an IANA time zone such as Asia/Tokyo, or local."
            case .searchSettings: "Find Zisla settings by a short keyword in the interface language. Returns public labels only."
            case .updateTasks: "Replace this chat's task list with up to 12 lines starting with [ ] or [x]. Mark only finished work as done."
            case .createNote: "Propose one new Quick Note in Apple Notes for the user to approve. Input is the full note text, title first."
            case .operateMac: "Use Computer Use to open apps, browse, play media, and control macOS. Input is a clear, concise instruction."
            case .updateMemory: "Replace this bot's persistent long-term memory with concise facts and user preferences to keep across future turns."
            case .manageMemory: "Manage structured Orbit memories (bot long-term memory, shared workspace memory, and daily logs). Input is JSON with action (remember/search/update/forget/list), optional scope (bot/shared/daily), category (preference/fact/decision/taskLog), content, query, id, tags."
            case .createBot: "Create a new Orbit bot. Input is a bot name or JSON with name, optional avatar (star/clover/cloud/cat/flower/drop), instructions, group, memory, skills, routine."
            case .listBots: "List Orbit bots with their name, group, hidden state, attached skills, and routine status. Input can be all or a group name."
            case .updateBot: "Update an Orbit bot's settings. Input is JSON with name (target) and optional instructions, avatar, group, memory, hidden, skills, newName, routine."
            case .messageBot: "Delegate a request to another Orbit bot by name and return its reply. Input is JSON with bot and message."
            case .manageSkills: "Manage shared reusable Orbit skills. Input is JSON with action (save/list/delete), optional name, instructions."
            }
        }

        func definition(for kind: AgentChannelProtocol) -> [String: Any] {
            var schema: [String: Any] = [
                "type": "object", "properties": ["input": ["type": "string"]],
                "required": ["input"],
            ]
            if kind != .geminiGenerateContent { schema["additionalProperties"] = false }
            let parameterKey = kind == .anthropicMessages ? "input_schema" : "parameters"
            if kind == .openAIResponses {
                return [
                    "type": "function",
                    "name": rawValue,
                    "description": description,
                    "parameters": schema,
                    "strict": false,
                ]
            }
            let spec: [String: Any] = [
                "name": rawValue, "description": description, parameterKey: schema,
            ]
            return kind == .openAICompatible ? ["type": "function", "function": spec] : spec
        }
    }

    public struct Call: Sendable, Equatable {
        public let id: String
        public let name: Name
        public let input: String
        // Gemini signs individual parts. Keep the provider ID optional and the signature in this turn only.
        let providerID: String?
        let signature: String?

        init(id: String, name: String, arguments: [String: String], providerID: String? = nil, signature: String? = nil) throws {
            let limit: Int
            guard !id.isEmpty, id.utf8.count <= 256, let tool = Name(rawValue: name) else {
                throw AIChatClientError.invalidResponse
            }
            switch tool {
            case .createNote: limit = 32_768
            case .updateMemory: limit = 65_536
            case .manageMemory: limit = 32_768
            case .createBot, .updateBot, .manageSkills: limit = 32_768
            case .messageBot: limit = 16_384
            case .updateTasks: limit = 4_096
            case .operateMac: limit = 2_048
            case .currentTime, .searchSettings, .listBots: limit = 256
            }
            guard arguments.count == 1,
                  let input = arguments["input"]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !input.isEmpty,
                  input.utf8.count <= limit else { throw AIChatClientError.invalidResponse }
            self.id = id
            self.name = tool
            self.input = input
            self.providerID = providerID
            self.signature = signature
        }
    }

    public typealias Result = (call: Call, output: String)
    public var rounds: [[Result]] = []
    public var allowsMacControl: Bool
    public var allowsMemory: Bool
    public var allowsBotManagement: Bool

    public init(allowsMacControl: Bool = false, allowsMemory: Bool = false, allowsBotManagement: Bool = false) {
        self.allowsMacControl = allowsMacControl
        self.allowsMemory = allowsMemory
        self.allowsBotManagement = allowsBotManagement
    }

    var enabledNames: [Name] {
        Name.allCases.filter {
            switch $0 {
            case .operateMac: allowsMacControl
            case .updateMemory, .manageMemory: allowsMemory
            case .createBot, .listBots, .updateBot, .messageBot, .manageSkills: allowsBotManagement
            default: true
            }
        }
    }

    func configure(_ body: inout [String: Any], protocolKind: AgentChannelProtocol) throws {
        let definitions = enabledNames.map { $0.definition(for: protocolKind) }
        if protocolKind == .geminiGenerateContent {
            guard var contents = body["contents"] as? [[String: Any]] else { throw AIChatClientError.invalidResponse }
            body["tools"] = [["functionDeclarations": definitions]]
            for round in rounds {
                let calls = round.map { result -> [String: Any] in
                    var call: [String: Any] = ["name": result.call.name.rawValue, "args": ["input": result.call.input]]
                    call["id"] = result.call.providerID
                    var part: [String: Any] = ["functionCall": call]
                    part["thoughtSignature"] = result.call.signature
                    return part
                }
                let results = round.map { result -> [String: Any] in
                    var response: [String: Any] = ["name": result.call.name.rawValue, "response": ["output": result.output]]
                    response["id"] = result.call.providerID
                    return ["functionResponse": response]
                }
                contents.append(["role": "model", "parts": calls])
                contents.append(["role": "user", "parts": results])
            }
            body["contents"] = contents
            return
        }
        if protocolKind == .openAIResponses {
            guard var input = body["input"] as? [[String: Any]] else { throw AIChatClientError.invalidResponse }
            body["tools"] = definitions
            for round in rounds {
                for result in round {
                    let call = result.call
                    let arguments = String(decoding: try JSONEncoder().encode(["input": call.input]), as: UTF8.self)
                    input.append([
                        "type": "function_call",
                        "call_id": call.id,
                        "name": call.name.rawValue,
                        "arguments": arguments,
                    ])
                    input.append([
                        "type": "function_call_output",
                        "call_id": call.id,
                        "output": result.output,
                    ])
                }
            }
            body["input"] = input
            return
        }
        guard var messages = body["messages"] as? [[String: Any]] else { throw AIChatClientError.invalidResponse }
        let openAI = protocolKind == .openAICompatible
        body["tools"] = definitions
        for round in rounds {
            let calls = try round.map { result -> [String: Any] in
                let call = result.call
                let input = ["input": call.input]
                if openAI {
                    let arguments = String(decoding: try JSONEncoder().encode(input), as: UTF8.self)
                    return ["type": "function", "id": call.id, "function": ["name": call.name.rawValue, "arguments": arguments]]
                }
                return ["type": "tool_use", "id": call.id, "name": call.name.rawValue, "input": input]
            }
            if openAI {
                messages.append(["role": "assistant", "tool_calls": calls])
                messages += round.map { ["role": "tool", "tool_call_id": $0.call.id, "content": $0.output] }
            } else {
                messages.append(["role": "assistant", "content": calls])
                let results = round.map { ["type": "tool_result", "tool_use_id": $0.call.id, "content": $0.output] }
                messages.append(["role": "user", "content": results])
            }
        }
        body["messages"] = messages
    }
}
