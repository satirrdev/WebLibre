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
import 'package:flutter/material.dart';
import 'package:flux_core/flux_core.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:weblibre/features/flux/data/flux_repository.dart';
import 'package:weblibre/features/flux/domain/flux_controller.dart';
import 'package:weblibre/features/flux/presentation/flux_glass.dart';

/// Visual editor for the Flux XML configs (PRD Phase 4, editor half).
///
/// The form is generated from the parsed config by flux_core
/// (`buildConfigForm`): every element with attributes becomes a card,
/// every attribute a control (switch / choice chips / text field).
/// Nothing is written while editing — changes are staged locally,
/// reviewed as a diff (with the ASCII preview for ui.xml), and only
/// then applied through the same agent workflow the Flux Agent panel
/// uses, so editor changes are validated, committed to history and
/// rollback-able. privacy.xml is Sensitive (PRD §18): the review
/// dialog is its confirmation.
class FluxEditorScreen extends ConsumerStatefulWidget {
  const FluxEditorScreen({super.key});

  @override
  ConsumerState<FluxEditorScreen> createState() => _FluxEditorScreenState();
}

class _FluxEditorScreenState extends ConsumerState<FluxEditorScreen> {
  static const _configs = [
    ('ui', 'UI'),
    ('browser', 'Browser'),
    ('privacy', 'Privasi'),
    ('gestures', 'Gesture'),
    ('downloads', 'Unduhan'),
    ('tabs', 'Tab'),
    ('ai', 'AI'),
  ];

  FluxRepository? _repo;
  String _configName = 'ui';
  FluxConfigForm? _form;
  final Map<String, String> _edits = {};
  String? _message;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = await ref.read(fluxRepositoryProvider.future);
      _repo = repo;
      _reloadForm();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Flux gagal dimuat: $e';
        });
      }
    }
  }

  void _reloadForm() {
    final repo = _repo;
    if (repo == null) return;
    final form = buildConfigForm(
      _configName,
      repo.agent.readConfig(_configName),
    );
    setState(() {
      _form = form;
      _edits.clear();
      _loading = false;
    });
  }

  void _selectConfig(String name) {
    if (name == _configName) return;
    _configName = name;
    _message = null;
    _reloadForm();
  }

  void _setField(FluxFormField field, String value) {
    setState(() {
      if (value == field.originalValue) {
        _edits.remove(field.key);
      } else {
        _edits[field.key] = value;
      }
    });
  }

  String _valueOf(FluxFormField field) =>
      _edits[field.key] ?? field.originalValue;

  ConfigPatch? get _patch => _form?.buildPatch(_edits);

  Future<void> _review() async {
    final repo = _repo;
    final form = _form;
    final patch = _patch;
    if (repo == null || form == null || patch == null) return;
    if (patch.changes.isEmpty) return;

    final List<String> diff;
    final String? preview;
    try {
      final before = repo.agent.readConfig(_configName);
      final after = applyPatch(before, patch);
      final issues = validateConfig(after);
      if (issues.isNotEmpty) {
        setState(() => _message = 'Perubahan ditolak: ${issues.join('; ')}');
        return;
      }
      diff = diffConfigs(before, after);
      preview = _configName == 'ui' ? previewUi(after) : null;
    } catch (e) {
      setState(() => _message = 'Perubahan ditolak: $e');
      return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          patch.isSensitive
              ? 'Terapkan perubahan sensitif?'
              : 'Terapkan perubahan?',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (patch.isSensitive) ...[
                const Text(
                  'Config ini menyangkut privasi (Sensitive). '
                  'Perubahan tetap tercatat di riwayat dan bisa '
                  'di-rollback dari panel Flux Agent.',
                ),
                const SizedBox(height: 12),
              ],
              Text(
                diff.join('\n'),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              if (preview != null) ...[
                const SizedBox(height: 12),
                Text(
                  preview,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _apply(patch);
  }

  Future<void> _apply(ConfigPatch patch) async {
    try {
      // The controller runs the agent workflow and, for ui.xml, syncs
      // the real browser toolbar; its state (history, live preview)
      // refreshes with the commit.
      final message = await ref
          .read(fluxControllerProvider.notifier)
          .applyExternalPatch(patch);
      _reloadForm();
      setState(() => _message = message);
    } catch (e) {
      setState(() => _message = 'Gagal menerapkan: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Flux Editor')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final form = _form;
    final patch = _patch;
    final changeCount = patch?.changes.length ?? 0;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (form == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_message ?? 'Config tidak tersedia.'),
        ),
      );
    }
    return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (name, label) in _configs)
                            ChoiceChip(
                              label: Text(label),
                              selected: _configName == name,
                              onSelected: (_) => _selectConfig(name),
                            ),
                        ],
                      ),
                      if (_configName == 'privacy') ...[
                        const SizedBox(height: 12),
                        const FluxGlassBackdrop(
                          radius: 24,
                          child: FluxGlassCard(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.lock_outline),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Config sensitif',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        'Menerapkan perubahan privasi selalu '
                                        'butuh konfirmasi dan tercatat di '
                                        'riwayat.',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        Text(_message!),
                      ],
                      const SizedBox(height: 8),
                      for (final section in form.sections) ...[
                        _SectionCard(
                          section: section,
                          valueOf: _valueOf,
                          onChanged: _setField,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
                if (changeCount > 0)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('$changeCount perubahan belum diterapkan'),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _edits.clear()),
                            child: const Text('Reset'),
                          ),
                          FilledButton.icon(
                            onPressed: _review,
                            icon: const Icon(Icons.preview_outlined),
                            label: const Text('Tinjau & Terapkan'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
  }
}

String _humanize(String name) {
  final spaced = name.replaceAll('-', ' ');
  return spaced.isEmpty
      ? spaced
      : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.section,
    required this.valueOf,
    required this.onChanged,
  });

  final FluxFormSection section;
  final String Function(FluxFormField) valueOf;
  final void Function(FluxFormField, String) onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _humanize(section.title),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final field in section.fields)
              _FieldRow(
                key: ValueKey(field.key),
                field: field,
                value: valueOf(field),
                onChanged: (v) => onChanged(field, v),
              ),
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final FluxFormField field;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = _humanize(field.attribute);
    return switch (field.kind) {
      FluxFieldKind.toggle => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: value == 'true',
        onChanged: (v) => onChanged(v ? 'true' : 'false'),
      ),
      FluxFieldKind.choice => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in field.options)
                  ChoiceChip(
                    label: Text(option),
                    selected: value == option,
                    onSelected: (_) => onChanged(option),
                  ),
              ],
            ),
          ],
        ),
      ),
      FluxFieldKind.number ||
      FluxFieldKind.text => _TextFieldRow(
        label: label,
        value: value,
        numeric: field.kind == FluxFieldKind.number,
        onChanged: onChanged,
      ),
    };
  }
}

/// Text input with its own controller so rebuilds of the surrounding
/// form (caused by other fields changing) never steal focus or reset
/// the caret while the user types.
class _TextFieldRow extends StatefulWidget {
  const _TextFieldRow({
    required this.label,
    required this.value,
    required this.numeric,
    required this.onChanged,
  });

  final String label;
  final String value;
  final bool numeric;
  final ValueChanged<String> onChanged;

  @override
  State<_TextFieldRow> createState() => _TextFieldRowState();
}

class _TextFieldRowState extends State<_TextFieldRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(_TextFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // External changes (Reset, config switch) refresh the text;
    // changes typed here already match and must not move the caret.
    if (widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: _controller,
        keyboardType: widget.numeric ? TextInputType.number : null,
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}
