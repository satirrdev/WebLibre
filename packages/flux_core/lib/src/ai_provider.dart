/// AI Provider abstraction (PRD §30, §30A). No vendor lock-in: the agent
/// core talks to [AiProvider] only. Adapters translate to
/// OpenAI-compatible (`POST /v1/chat/completions`, `/v1/responses`) or
/// Anthropic-compatible (`POST /v1/messages`) wire formats.
///
/// Secrets are never handled here as values: a provider config carries an
/// `apiKeyRef` that the platform layer resolves from Android Keystore at
/// request time (PRD §30A.9).
library;

import 'dart:convert';

enum ProviderType { openAiCompatible, anthropicCompatible, local, custom }

enum ModelCapability { streaming, toolCalling, vision, reasoning, structuredOutput, jsonMode, longContext }

class ProviderConfig {
  const ProviderConfig({
    required this.name,
    required this.type,
    required this.endpoint,
    required this.model,
    this.apiKeyRef,
    this.temperature = 0.2,
    this.timeoutSeconds = 60,
  });

  final String name;
  final ProviderType type;

  /// Base endpoint, e.g. `https://gateway.example.com/v1` or
  /// `http://127.0.0.1:8080/v1` for a local server (PRD §30A.4: localhost
  /// over HTTP is allowed when the user configured it deliberately).
  final String endpoint;
  final String model;

  /// Reference into secure storage, never the secret itself.
  final String? apiKeyRef;
  final double temperature;
  final int timeoutSeconds;
}

class AiMessage {
  const AiMessage(this.role, this.content);
  final String role; // system | user | assistant | tool
  final String content;
}

class AiToolSpec {
  const AiToolSpec({required this.name, required this.description, required this.parametersJsonSchema});
  final String name;
  final String description;
  final Map<String, dynamic> parametersJsonSchema;
}

class AiRequestSpec {
  const AiRequestSpec({required this.url, required this.headers, required this.body});
  final String url;
  final Map<String, String> headers;
  final Map<String, dynamic> body;
  String get bodyJson => jsonEncode(body);
}

class AiResponse {
  const AiResponse({required this.text, this.toolCalls = const []});
  final String text;
  final List<({String name, Map<String, dynamic> arguments})> toolCalls;
}

/// Builds provider-specific requests and normalizes responses. Transport
/// (HTTP) lives in the platform layer so this core stays testable and the
/// browser keeps working fully without any AI provider (PRD §30A.11).
abstract class AiProviderAdapter {
  ProviderConfig get config;
  Set<ModelCapability> get capabilities;
  AiRequestSpec buildRequest(List<AiMessage> messages, {List<AiToolSpec> tools = const []});

  /// Tool format translation (PRD §30A.7): Flux tools stay identical,
  /// each adapter renders them in its provider's format.
  dynamic encodeTool(AiToolSpec tool);
  AiResponse normalizeResponse(Map<String, dynamic> json);
}

class OpenAiCompatibleAdapter implements AiProviderAdapter {
  OpenAiCompatibleAdapter(this.config);
  @override
  final ProviderConfig config;
  @override
  Set<ModelCapability> get capabilities =>
      {ModelCapability.streaming, ModelCapability.toolCalling, ModelCapability.jsonMode};

  @override
  dynamic encodeTool(AiToolSpec tool) => {
        'type': 'function',
        'function': {
          'name': tool.name,
          'description': tool.description,
          'parameters': tool.parametersJsonSchema,
        },
      };

  @override
  AiRequestSpec buildRequest(List<AiMessage> messages, {List<AiToolSpec> tools = const []}) {
    return AiRequestSpec(
      url: '${config.endpoint}/chat/completions',
      headers: {'content-type': 'application/json'},
      body: {
        'model': config.model,
        'temperature': config.temperature,
        'messages': messages.map((m) => {'role': m.role, 'content': m.content}).toList(),
        if (tools.isNotEmpty) 'tools': tools.map(encodeTool).toList(),
      },
    );
  }

  @override
  AiResponse normalizeResponse(Map<String, dynamic> json) {
    final choices = json['choices'] as List? ?? const [];
    if (choices.isEmpty) return const AiResponse(text: '');
    final message = (choices.first as Map)['message'] as Map? ?? const {};
    final calls = <({String name, Map<String, dynamic> arguments})>[];
    for (final raw in (message['tool_calls'] as List? ?? const [])) {
      final fn = (raw as Map)['function'] as Map? ?? const {};
      final argsRaw = fn['arguments'];
      calls.add((
        name: fn['name'] as String? ?? '',
        arguments: argsRaw is String
            ? (jsonDecode(argsRaw) as Map).cast<String, dynamic>()
            : (argsRaw as Map? ?? const {}).cast<String, dynamic>(),
      ));
    }
    return AiResponse(text: message['content'] as String? ?? '', toolCalls: calls);
  }
}

class AnthropicCompatibleAdapter implements AiProviderAdapter {
  AnthropicCompatibleAdapter(this.config);
  @override
  final ProviderConfig config;
  @override
  Set<ModelCapability> get capabilities =>
      {ModelCapability.streaming, ModelCapability.toolCalling, ModelCapability.reasoning};

  @override
  dynamic encodeTool(AiToolSpec tool) => {
        'name': tool.name,
        'description': tool.description,
        'input_schema': tool.parametersJsonSchema,
      };

  @override
  AiRequestSpec buildRequest(List<AiMessage> messages, {List<AiToolSpec> tools = const []}) {
    final system = messages.where((m) => m.role == 'system').map((m) => m.content).join('\n');
    return AiRequestSpec(
      url: '${config.endpoint}/v1/messages',
      headers: {'content-type': 'application/json', 'anthropic-version': '2023-06-01'},
      body: {
        'model': config.model,
        'temperature': config.temperature,
        'max_tokens': 4096,
        if (system.isNotEmpty) 'system': system,
        'messages': messages
            .where((m) => m.role != 'system')
            .map((m) => {'role': m.role == 'assistant' ? 'assistant' : 'user', 'content': m.content})
            .toList(),
        if (tools.isNotEmpty) 'tools': tools.map(encodeTool).toList(),
      },
    );
  }

  @override
  AiResponse normalizeResponse(Map<String, dynamic> json) {
    final content = json['content'] as List? ?? const [];
    final text = StringBuffer();
    final calls = <({String name, Map<String, dynamic> arguments})>[];
    for (final block in content) {
      final b = block as Map;
      if (b['type'] == 'text') text.write(b['text'] ?? '');
      if (b['type'] == 'tool_use') {
        calls.add((
          name: b['name'] as String? ?? '',
          arguments: (b['input'] as Map? ?? const {}).cast<String, dynamic>(),
        ));
      }
    }
    return AiResponse(text: text.toString(), toolCalls: calls);
  }
}

AiProviderAdapter adapterFor(ProviderConfig config) => switch (config.type) {
      ProviderType.anthropicCompatible => AnthropicCompatibleAdapter(config),
      _ => OpenAiCompatibleAdapter(config),
    };

/// Multi-model agent routing (PRD §30A.5): primary / fast / reasoning /
/// fallback can each point at a different provider and model.
class AgentModelRouting {
  const AgentModelRouting({required this.primary, this.fast, this.reasoning, this.fallback});
  final ProviderConfig primary;
  final ProviderConfig? fast;
  final ProviderConfig? reasoning;
  final ProviderConfig? fallback;
}
