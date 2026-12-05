/*
 * Copyright (c) 2024-2026 Fabian Freund.
 *
 * This file is part of WebLibre
 * (see https://weblibre.eu).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as
 * published by the Free Software Foundation, either version 3 of the
 * License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flux_core/flux_core.dart';
import 'package:http/http.dart' as http;
import 'package:weblibre/features/flux/data/flux_repository.dart';

/// The non-secret half of the AI provider setup, read from ai.xml.
/// The secret itself never lives in a config: ai.xml only carries the
/// [FluxAiService.keyRef] reference (PRD §30A.9).
class FluxAiSettings {
  const FluxAiSettings({
    required this.configured,
    required this.type,
    required this.endpoint,
    required this.model,
  });

  final bool configured;

  /// Wire format family: 'openai' | 'anthropic' | 'local' | 'custom'.
  /// Everything except 'anthropic' speaks the OpenAI wire format.
  final String type;
  final String endpoint;
  final String model;

  bool get isAnthropic => type == 'anthropic';
}

/// Talks to the user's configured AI provider (PRD §30A) and stores
/// its API key in the platform secure storage (Android Keystore via
/// flutter_secure_storage). flux_core builds the request and parses
/// the response; this class is only transport + secrets.
class FluxAiService {
  const FluxAiService();

  /// Secure-storage key the provider element in ai.xml points at via
  /// its `api-key-ref` attribute.
  static const keyRef = 'flux-ai-api-key';

  static const _storage = FlutterSecureStorage();

  FluxAiSettings readSettings(FluxRepository repo) {
    final ai = repo.agent.readConfig('ai');
    final agent = ai.find('agent');
    final provider = ai.find('providers')?.find('provider');
    return FluxAiSettings(
      configured: agent?.attributes['ai-configured'] == 'true',
      type: provider?.attributes['type'] ?? 'local',
      endpoint: provider?.attributes['endpoint'] ?? '',
      model: provider?.attributes['model'] ?? '',
    );
  }

  Future<bool> hasApiKey() => _storage.containsKey(key: keyRef);

  /// Persists the setup: non-secret fields go into ai.xml through the
  /// normal patch workflow (so the change is in history), the key —
  /// when [apiKey] is non-null — goes to secure storage only. An
  /// empty [apiKey] deletes a previously stored key.
  Future<void> saveSettings(
    FluxRepository repo, {
    required String type,
    required String endpoint,
    required String model,
    String? apiKey,
  }) async {
    final patch = ConfigPatch(
      configName: 'ai',
      label: 'Pengaturan provider AI',
      changes: [
        ConfigChange(
          path: 'agent',
          attribute: 'ai-configured',
          value: 'true',
        ),
        ConfigChange(
          path: 'providers/provider',
          attribute: 'type',
          value: type,
        ),
        ConfigChange(
          path: 'providers/provider',
          attribute: 'endpoint',
          value: endpoint,
        ),
        ConfigChange(
          path: 'providers/provider',
          attribute: 'model',
          value: model,
        ),
        ConfigChange(
          path: 'providers/provider',
          attribute: 'api-key-ref',
          value: keyRef,
        ),
        ConfigChange(
          path: 'agent/models/primary',
          attribute: 'model',
          value: model,
        ),
      ],
    );
    repo.agent.runPatch(patch);
    if (apiKey != null) {
      if (apiKey.isEmpty) {
        await _storage.delete(key: keyRef);
      } else {
        await _storage.write(key: keyRef, value: apiKey);
      }
    }
  }

  /// Asks the configured model for a patch for [utterance]. Throws a
  /// readable [FluxAiException] on any transport or provider problem;
  /// returns null when the model answered in plain text instead of
  /// calling the patch tool (its text is included in the result).
  Future<({ConfigPatch patch, String summary})?> ask(
    FluxRepository repo,
    String utterance,
  ) async {
    final settings = readSettings(repo);
    final config = ProviderConfig(
      name: 'flux-ai',
      type: settings.isAnthropic
          ? ProviderType.anthropicCompatible
          : ProviderType.openAiCompatible,
      endpoint: settings.endpoint.replaceAll(RegExp(r'/+$'), ''),
      model: settings.model,
      apiKeyRef: keyRef,
    );
    final adapter = adapterFor(config);
    final configs = <String, String>{
      for (final name in aiEditableConfigs)
        if (repo.history.currentText(name) != null)
          name: repo.history.currentText(name)!,
    };
    final spec = adapter.buildRequest(
      buildAgentMessages(utterance: utterance, currentConfigs: configs),
      tools: [fluxPatchTool()],
    );
    final key = await _storage.read(key: keyRef);
    final headers = {
      ...spec.headers,
      if (key != null && key.isNotEmpty)
        if (settings.isAnthropic)
          'x-api-key': key
        else
          'Authorization': 'Bearer $key',
    };

    final http.Response response;
    try {
      response = await http
          .post(Uri.parse(spec.url), headers: headers, body: spec.bodyJson)
          .timeout(Duration(seconds: config.timeoutSeconds));
    } catch (e) {
      throw FluxAiException('Tidak bisa menghubungi provider AI: $e');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = response.body;
      throw FluxAiException(
        'Provider AI menjawab HTTP ${response.statusCode}: '
        '${body.length > 200 ? '${body.substring(0, 200)}…' : body}',
      );
    }
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const FluxAiException('Jawaban provider AI bukan JSON valid.');
    }
    final normalized = adapter.normalizeResponse(json);
    final result = patchFromAiResponse(normalized);
    if (result == null && normalized.text.trim().isNotEmpty) {
      throw FluxAiException('AI menjawab tanpa perubahan: ${normalized.text.trim()}');
    }
    return result;
  }
}

class FluxAiException implements Exception {
  const FluxAiException(this.message);
  final String message;
  @override
  String toString() => message;
}
