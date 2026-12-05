import 'package:flux_core/flux_core.dart';
import 'package:test/test.dart';

const _uiXml = '''
<browser-ui version="1">
  <layout type="stack">
    <address-bar position="top" floating="false" style="glass" visible="true"/>
    <tabs style="list" position="bottom" animation="true" visible="true"/>
  </layout>
  <theme ref="glass"/>
  <animation duration="180ms" easing="ease-out"/>
</browser-ui>
''';

const _gesturesXml = '''
<gestures version="1">
  <gesture action="back" trigger="swipe-right-edge"/>
  <gesture action="forward" trigger="swipe-left-edge"/>
  <gesture action="reload" trigger="pull-down"/>
</gestures>
''';

const _privacyXml = '''
<privacy version="1">
  <shield enabled="true" level="standard"/>
  <cookies mode="allow-all"/>
  <filter-lists>
    <list name="default-ads"/>
    <list name="default-trackers"/>
  </filter-lists>
</privacy>
''';

void main() {
  group('buildConfigForm', () {
    test('ui config: sections follow document order, root version excluded',
        () {
      final form = buildConfigForm('ui', parseFluxXml(_uiXml));
      expect(
        form.sections.map((s) => s.path),
        ['layout', 'layout/address-bar', 'layout/tabs', 'theme', 'animation'],
      );
      expect(form.fields.any((f) => f.attribute == 'version'), isFalse);
    });

    test('kind inference: bool -> toggle, registry enum -> choice', () {
      final form = buildConfigForm('ui', parseFluxXml(_uiXml));
      final byKey = {for (final f in form.fields) f.key: f};
      expect(byKey['layout/address-bar.visible']!.kind, FluxFieldKind.toggle);
      expect(byKey['layout/address-bar.floating']!.kind, FluxFieldKind.toggle);
      final style = byKey['layout/tabs.style']!;
      expect(style.kind, FluxFieldKind.choice);
      expect(style.options, ['list', 'grid', 'carousel']);
      final position = byKey['layout/address-bar.position']!;
      expect(position.kind, FluxFieldKind.choice);
      expect(position.options, contains('bottom-right'));
      // Free-form registry attribute (null domain) stays text.
      expect(byKey['layout/address-bar.style']!.kind, FluxFieldKind.text);
      expect(byKey['animation.duration']!.kind, FluxFieldKind.text);
    });

    test('repeated siblings get indexed paths and numbered titles', () {
      final form = buildConfigForm('gestures', parseFluxXml(_gesturesXml));
      expect(form.sections.map((s) => s.path),
          ['gesture[0]', 'gesture[1]', 'gesture[2]']);
      expect(form.sections.map((s) => s.title),
          ['gesture #1', 'gesture #2', 'gesture #3']);
    });

    test('privacy: shield level is a known-domain choice', () {
      final form = buildConfigForm('privacy', parseFluxXml(_privacyXml));
      final byKey = {for (final f in form.fields) f.key: f};
      expect(byKey['shield.level']!.kind, FluxFieldKind.choice);
      expect(byKey['shield.level']!.options, ['off', 'standard', 'strict']);
      expect(byKey['shield.enabled']!.kind, FluxFieldKind.toggle);
      // Container without attributes is walked through, not a section.
      expect(form.sections.map((s) => s.path),
          containsAll(['filter-lists/list[0]', 'filter-lists/list[1]']));
    });
  });

  group('buildPatch + applyPatch round trip', () {
    test('only changed values become changes', () {
      final form = buildConfigForm('ui', parseFluxXml(_uiXml));
      final patch = form.buildPatch({
        'layout/tabs.style': 'grid',
        'layout/tabs.position': 'bottom', // unchanged
        'layout/address-bar.visible': 'false',
        'bogus.key': 'x', // not part of the form
      });
      expect(patch.configName, 'ui');
      expect(patch.changes, hasLength(2));
      expect(patch.changes.map((c) => c.toString()),
          containsAll(['layout/tabs.style = grid', 'layout/address-bar.visible = false']));
    });

    test('indexed paths patch the right repeated element', () {
      final root = parseFluxXml(_gesturesXml);
      final form = buildConfigForm('gestures', root);
      final patch = form.buildPatch({'gesture[1].action': 'forward-tab'});
      final next = applyPatch(root, patch);
      final gestures = next.findAll('gesture');
      expect(gestures[0].attributes['action'], 'back');
      expect(gestures[1].attributes['action'], 'forward-tab');
      expect(gestures[2].attributes['action'], 'reload');
      // The original tree is untouched (applyPatch deep-copies).
      expect(root.findAll('gesture')[1].attributes['action'], 'forward');
    });

    test('no edits produce an empty patch', () {
      final form = buildConfigForm('privacy', parseFluxXml(_privacyXml));
      expect(form.buildPatch({}).changes, isEmpty);
    });
  });
}
