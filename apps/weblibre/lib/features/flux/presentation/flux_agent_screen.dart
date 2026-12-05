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
// Flux Agent screen (PRD §23). Strings are Indonesian literals for now;
// they move into the ARB files when the feature leaves its first
// integration pass, like every other feature's strings.
import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flux_core/flux_core.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:weblibre/features/flux/data/flux_repository.dart';
import 'package:weblibre/features/flux/domain/flux_controller.dart';

class FluxAgentScreen extends ConsumerStatefulWidget {
  const FluxAgentScreen({super.key});

  @override
  ConsumerState<FluxAgentScreen> createState() => _FluxAgentScreenState();
}

class _FluxAgentScreenState extends ConsumerState<FluxAgentScreen> {
  final _inputController = TextEditingController();
  final _profileNameController = TextEditingController(text: 'Profil Saya');

  @override
  void dispose() {
    _inputController.dispose();
    _profileNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flux = ref.watch(fluxControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Flux Agent')),
      body: flux.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Flux gagal dimuat: $error'),
          ),
        ),
        data: (state) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _LiveChromePreview(state: state),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('Tema: ${state.themeRef}')),
                Chip(label: Text('Address bar: ${state.addressBarPosition}')),
                Chip(label: Text('Tab: ${state.tabsStyle}')),
                Chip(
                  label: Text(
                    'Navigasi: ${state.navigationVisible ? 'tampil' : 'tersembunyi'}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Mau mengubah apa?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _inputController,
              decoration: const InputDecoration(
                hintText:
                    'mis. address bar ke bawah, tab jadi carousel, tema gelap',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _propose(),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _propose,
                icon: const Icon(Icons.preview_outlined),
                label: const Text('Preview Changes'),
              ),
            ),
            if (state.lastMessage != null) ...[
              const SizedBox(height: 12),
              Text(state.lastMessage!),
            ],
            if (state.mappingApplied.isNotEmpty ||
                state.mappingUnsupported.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Toolbar browser asli',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final line in state.mappingApplied)
                Text('✓ $line', style: Theme.of(context).textTheme.bodySmall),
              for (final line in state.mappingUnsupported)
                Text(
                  'Belum didukung: $line',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
            if (state.pending != null) ...[
              const SizedBox(height: 16),
              _ProposalCard(proposal: state.pending!),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Text(
                  'Config History',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => ref
                      .read(fluxControllerProvider.notifier)
                      .resetToDefaults(),
                  child: const Text('Reset ke bawaan'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Profil Flux', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'Ekspor membungkus konfigurasi saat ini jadi satu file zip '
              'untuk dibagikan (tanpa ai.xml dan tanpa kredensial apa pun). '
              'Impor selalu menampilkan isi dan perbedaannya dulu sebelum diterapkan.',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _profileNameController,
              decoration: const InputDecoration(
                labelText: 'Nama profil untuk ekspor',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _exportProfile,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Ekspor zip'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _importProfile,
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Impor zip'),
                ),
              ],
            ),
            if (state.history.isEmpty)
              const Text('Belum ada perubahan dari Agent.'),
            for (final entry in state.history)
              ListTile(
                dense: true,
                title: Text('#${entry.id} ${entry.label}'),
                subtitle: Text(entry.configName),
                trailing: entry.previousText.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () => ref
                            .read(fluxControllerProvider.notifier)
                            .rollback(entry.id),
                        child: const Text('Rollback'),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  void _propose() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    ref.read(fluxControllerProvider.notifier).propose(text);
  }

  Future<void> _exportProfile() async {
    final controller = ref.read(fluxControllerProvider.notifier);
    final name = _profileNameController.text.trim();
    final bytes = await controller.exportProfile(name);
    final dir = await getTemporaryDirectory();
    final safeName = name.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final file = File('${dir.path}/flux-profile-$safeName.zip');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Profil Flux: ${name.isEmpty ? 'Profil Flux' : name}',
      ),
    );
  }

  Future<void> _importProfile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result.isEmpty || result.first.path == null) return;
    final bytes = await File(result.first.path!).readAsBytes();
    if (!mounted) return;

    final controller = ref.read(fluxControllerProvider.notifier);
    final ImportedProfilePreview preview;
    try {
      preview = await controller.previewImport(bytes);
    } on FluxProfileException catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Profil ditolak'),
          content: Text(e.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    await _showImportPreview(preview);
  }

  Future<void> _showImportPreview(ImportedProfilePreview preview) async {
    final manifest = preview.profile.manifest;
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Impor "${manifest.name}"?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (manifest.description.isNotEmpty) Text(manifest.description),
              if (manifest.author.isNotEmpty)
                Text('oleh ${manifest.author} · v${manifest.version}'),
              if (manifest.tags.isNotEmpty)
                Text('tag: ${manifest.tags.join(', ')}'),
              const SizedBox(height: 12),
              for (final entry in preview.diffs.entries) ...[
                Text(
                  '${entry.key}.xml',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (entry.value.isEmpty)
                  const Text('(tidak berubah)')
                else
                  for (final line in entry.value.take(12))
                    Text(
                      line,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                const SizedBox(height: 8),
              ],
              if (!preview.isValid) ...[
                Text(
                  'Profil ini TIDAK valid dan tidak bisa diterapkan:',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                for (final entry in preview.problems.entries)
                  for (final issue in entry.value) Text('${entry.key}: $issue'),
              ] else if (preview.touchesPrivacy)
                const Text(
                  'Profil ini mengubah privacy.xml (Sensitive). Menekan '
                  '"Terapkan" berarti kamu mengonfirmasi perubahan privasi itu.',
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          if (preview.isValid)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Terapkan'),
            ),
        ],
      ),
    );
    if (apply == true) {
      await ref
          .read(fluxControllerProvider.notifier)
          .applyImportedProfile(preview);
    }
  }
}

/// Renders the current Flux UI config as a small live browser chrome.
/// Because it watches the controller state, an applied patch re-renders
/// it immediately — the visible hot reload (PRD §13).
class _LiveChromePreview extends StatelessWidget {
  const _LiveChromePreview({required this.state});

  final FluxUiState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final addressBar = _GlassBar(
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 16),
          const SizedBox(width: 8),
          const Expanded(child: Text('weblibre.eu')),
          if (state.agentVisible) const Icon(Icons.auto_awesome, size: 16),
        ],
      ),
    );
    final navigation = Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: const [
        Icon(Icons.arrow_back, size: 18),
        Icon(Icons.arrow_forward, size: 18),
        Icon(Icons.refresh, size: 18),
      ],
    );
    final tabs = Row(
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(
                  state.tabsStyle == 'carousel' ? 16 : 8,
                ),
              ),
              child: Text(
                'Tab ${i + 1}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
      ],
    );

    final top = <Widget>[];
    final bottom = <Widget>[];
    if (state.addressBarPosition == 'bottom') {
      bottom.add(addressBar);
    } else {
      top.add(addressBar);
    }
    if (state.navigationVisible) {
      if (state.addressBarPosition == 'bottom') {
        bottom.add(navigation);
      } else {
        top.add(navigation);
      }
    }
    bottom.add(tabs);

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [scheme.primaryContainer, scheme.tertiaryContainer],
          ),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            for (final w in top)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: w),
            Container(
              height: 110,
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(child: Text('Web Content')),
            ),
            const SizedBox(height: 8),
            for (final w in bottom)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: w),
          ],
        ),
      ),
    );
  }
}

class _GlassBar extends StatelessWidget {
  const _GlassBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ProposalCard extends ConsumerWidget {
  const _ProposalCard({required this.proposal});

  final FluxProposal proposal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(fluxControllerProvider.notifier);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Preview Changes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                Chip(label: Text('Risk: ${proposal.risk}')),
              ],
            ),
            const SizedBox(height: 8),
            Text(proposal.summary),
            const SizedBox(height: 8),
            for (final line in proposal.diff)
              Text(
                line,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            const SizedBox(height: 8),
            SelectableText(
              proposal.preview,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: controller.cancelPending,
                  child: const Text('Batal'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: controller.applyPending,
                  child: const Text('Apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
