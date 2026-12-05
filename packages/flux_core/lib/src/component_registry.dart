/// Component Registry (PRD §28). The agent may only use components that
/// are registered here, and only the attributes listed for each one.
library;

class ComponentSpec {
  const ComponentSpec(this.name, this.attributes);
  final String name;

  /// attribute name -> allowed values, or null for free-form values.
  final Map<String, Set<String>?> attributes;
}

const Set<String> _bool = {'true', 'false'};
const Set<String> _position = {'top', 'bottom', 'bottom-right', 'bottom-left', 'left', 'right'};

final Map<String, ComponentSpec> componentRegistry = {
  'address-bar': ComponentSpec('address-bar', {
    'position': _position,
    'floating': _bool,
    'style': null,
    'visible': _bool,
  }),
  'navigation': ComponentSpec('navigation', {
    'position': _position,
    'back': _bool,
    'forward': _bool,
    'reload': _bool,
    'visible': _bool,
  }),
  'navigation-bar': ComponentSpec('navigation-bar', {
    'position': _position,
    'visible': _bool,
  }),
  'tabs': ComponentSpec('tabs', {
    'style': {'list', 'grid', 'carousel'},
    'position': _position,
    'animation': _bool,
    'visible': _bool,
  }),
  'tab-strip': ComponentSpec('tab-strip', {
    'style': {'list', 'grid', 'carousel'},
    'position': _position,
    'visible': _bool,
  }),
  'tab-grid': ComponentSpec('tab-grid', {'position': _position, 'visible': _bool}),
  'web-content': ComponentSpec('web-content', {'visible': _bool}),
  'ai-agent': ComponentSpec('ai-agent', {
    'position': _position,
    'style': null,
    'visible': _bool,
  }),
  'status-bar': ComponentSpec('status-bar', {'visible': _bool}),
  'bookmark-button': ComponentSpec('bookmark-button', {'visible': _bool}),
  'download-button': ComponentSpec('download-button', {'visible': _bool}),
  'theme': ComponentSpec('theme', {'ref': null, 'name': null}),
  'layout': ComponentSpec('layout', {
    'type': {'stack'},
  }),
  'animation': ComponentSpec('animation', {'duration': null, 'easing': null}),
};

bool isRegisteredComponent(String name) => componentRegistry.containsKey(name);
