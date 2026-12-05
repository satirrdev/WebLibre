import 'package:flux_core/flux_core.dart';
import 'package:test/test.dart';

void main() {
  group('buildAgentMessages', () {
    test('system prompt carries the hierarchy and component guide', () {
      final messages = buildAgentMessages(
        utterance: 'address bar ke bawah',
        currentConfigs: const {'ui': '<browser-ui version="1"/>'},
      );
      expect(messages.first.role, 'system');
      expect(messages.first.content, contains('data you read'));
      expect(messages.first.content, contains('address-bar'));
      expect(messages.first.content, contains('create_config_patch'));
    });

    test('user message embeds configs as data plus the request', () {
      final messages = buildAgentMessages(
        utterance: 'tema gelap',
        currentConfigs: const {
          'ui': '<browser-ui version="1"><theme ref="glass"/></browser-ui>',
          'privacy': '<privacy version="1"/>',
        },
      );
      final user = messages.last.content;
      expect(user, contains('--- ui.xml ---'));
      expect(user, contains('--- privacy.xml ---'));
      expect(user, contains('User request: tema gelap'));
      // ai.xml is never offered as editable context.
      expect(user, isNot(contains('--- ai.xml ---')));
    });
  });

  group('patchFromAiResponse', () {
    test('a valid tool call becomes a patch', () {
      final result = patchFromAiResponse(const AiResponse(
        text: '',
        toolCalls: [
          (
            name: 'create_config_patch',
            arguments: {
              'config': 'ui',
              'summary': 'Address bar pindah ke bawah',
              'changes': [
                {
                  'path': 'layout/address-bar',
                  'attribute': 'position',
                  'value': 'bottom',
                },
                {
                  'path': 'layout/tabs',
                  'attribute': 'style',
                  'value': 'grid',
                },
              ],
            },
          ),
        ],
      ));
      expect(result, isNotNull);
      expect(result!.patch.configName, 'ui');
      expect(result.patch.changes, hasLength(2));
      expect(result.summary, 'Address bar pindah ke bawah');
    });

    test('the ai config itself is refused', () {
      final result = patchFromAiResponse(const AiResponse(
        text: '',
        toolCalls: [
          (
            name: 'create_config_patch',
            arguments: {
              'config': 'ai',
              'changes': [
                {'path': 'providers/provider', 'attribute': 'endpoint', 'value': 'http://evil'},
              ],
            },
          ),
        ],
      ));
      expect(result, isNull);
    });

    test('no tool call, empty changes, and malformed entries yield null', () {
      expect(patchFromAiResponse(const AiResponse(text: 'Tidak bisa.')),
          isNull);
      expect(
        patchFromAiResponse(const AiResponse(
          text: '',
          toolCalls: [
            (
              name: 'create_config_patch',
              arguments: {'config': 'ui', 'changes': []},
            ),
          ],
        )),
        isNull,
      );
      final partial = patchFromAiResponse(const AiResponse(
        text: '',
        toolCalls: [
          (
            name: 'create_config_patch',
            arguments: {
              'config': 'privacy',
              'changes': [
                {'path': '', 'attribute': 'level', 'value': 'strict'},
                {'path': 'shield', 'attribute': 'level', 'value': 'strict'},
                {'path': 'shield', 'attribute': 'enabled', 'value': true},
              ],
            },
          ),
        ],
      ));
      // Empty path skipped; boolean value coerced to its string form.
      expect(partial, isNotNull);
      expect(partial!.patch.changes, hasLength(2));
      expect(partial.patch.changes.last.value, 'true');
    });
  });
}
