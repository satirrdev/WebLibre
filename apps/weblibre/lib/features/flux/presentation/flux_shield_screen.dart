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
// Flux Shield (PRD §22): a simple privacy summary, not a reactor panel.
// Numbers are Gecko's real content-blocking statistics
// (trackerStatisticsProvider). Gecko does not count ads separately —
// uBlock Origin blocks those and exposes no counter here — and Safe
// Browsing has no per-page count either, so the screen says exactly
// that instead of inventing figures.
import 'package:flutter/material.dart';
import 'package:flutter_mozilla_components/flutter_mozilla_components.dart'
    show TrackingProtectionPolicy;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:weblibre/features/flux/domain/flux_shield_controller.dart';
import 'package:weblibre/features/flux/presentation/flux_glass.dart';
import 'package:weblibre/features/geckoview/features/browser/domain/entities/blocked_trackers.dart';
import 'package:weblibre/features/geckoview/features/browser/domain/providers/blocked_trackers.dart';
import 'package:weblibre/features/user/domain/repositories/engine_settings.dart';

String _categoryLabel(BlockedTrackerCategory category) => switch (category) {
  BlockedTrackerCategory.crossSiteCookies => 'Cookie lintas situs',
  BlockedTrackerCategory.socialMedia => 'Pelacak media sosial',
  BlockedTrackerCategory.fingerprinters => 'Fingerprinting',
  BlockedTrackerCategory.cryptominers => 'Cryptominer',
  BlockedTrackerCategory.trackingContent => 'Konten pelacak',
  BlockedTrackerCategory.redirectTrackers => 'Pelacak redirect',
};

class FluxShieldScreen extends ConsumerWidget {
  const FluxShieldScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shield = ref.watch(fluxShieldControllerProvider);
    final stats = ref.watch(trackerStatisticsProvider);
    final policy = ref.watch(
      storedEngineSettingsProvider.select((s) => s.trackingProtectionPolicy),
    );
    final recording = ref.watch(
      storedEngineSettingsProvider.select((s) => s.useContentBlockingDatabase),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Flux Shield')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatsCard(stats: stats, recording: recording),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Perlindungan Pelacakan (Gecko)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Mengubah level juga memperbarui privacy.xml lewat Agent. '
                    'Perubahan privasi bersifat Sensitive, jadi selalu diminta konfirmasi.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  RadioGroup<TrackingProtectionPolicy>(
                    groupValue: policy,
                    onChanged: (value) {
                      if (value == null || value == policy) return;
                      _confirmLevel(context, ref, value);
                    },
                    child: Column(
                      children: [
                        const RadioListTile<TrackingProtectionPolicy>.adaptive(
                          value: TrackingProtectionPolicy.none,
                          title: Text('Mati'),
                          subtitle: Text(
                            'Tanpa pemblokiran pelacak dari Gecko',
                          ),
                        ),
                        const RadioListTile<TrackingProtectionPolicy>.adaptive(
                          value: TrackingProtectionPolicy.recommended,
                          title: Text('Standar'),
                          subtitle: Text('Seimbang, bawaan Firefox/WebLibre'),
                        ),
                        const RadioListTile<TrackingProtectionPolicy>.adaptive(
                          value: TrackingProtectionPolicy.strict,
                          title: Text('Ketat'),
                          subtitle: Text(
                            'Lebih banyak diblokir, sebagian situs bisa rusak',
                          ),
                        ),
                        if (policy == TrackingProtectionPolicy.custom)
                          const RadioListTile<
                            TrackingProtectionPolicy
                          >.adaptive(
                            value: TrackingProtectionPolicy.custom,
                            title: Text(
                              'Kustom (diatur di Pengaturan Privasi)',
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rekam statistik Shield'),
                    subtitle: const Text(
                      'Database pemblokiran konten Gecko, di perangkat saja',
                    ),
                    value: recording,
                    onChanged: (value) =>
                        _confirmRecording(context, ref, value),
                  ),
                  shield.when(
                    loading: () => const SizedBox.shrink(),
                    error: (error, _) =>
                        Text('privacy.xml gagal dibaca: $error'),
                    data: (state) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Chip(
                              label: Text(
                                'privacy.xml: shield ${state.shieldEnabled ? 'on' : 'off'} · ${state.level}',
                              ),
                            ),
                            Chip(
                              label: Text(
                                'trackers ${state.trackersBlock ? 'block' : 'allow'}',
                              ),
                            ),
                            Chip(
                              label: Text(
                                'ads ${state.adsBlock ? 'block' : 'allow'}',
                              ),
                            ),
                            Chip(
                              label: Text(
                                'fingerprinting ${state.fingerprintingProtection ? 'on' : 'off'}',
                              ),
                            ),
                            Chip(
                              label: Text(
                                'telemetry ${state.telemetryEnabled ? 'on' : 'off'}',
                              ),
                            ),
                          ],
                        ),
                        if (state.lastMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(state.lastMessage!),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Iklan diblokir oleh uBlock Origin; Gecko tidak menghitungnya, '
                    'jadi tidak ada angka iklan di sini. Situs berbahaya diblokir '
                    'Gecko (Safe Browsing) tanpa penghitung terpisah. Per-situs: '
                    'buka panel perlindungan pelacakan dari address bar saat browsing.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLevel(
    BuildContext context,
    WidgetRef ref,
    TrackingProtectionPolicy policy,
  ) async {
    final level = switch (policy) {
      TrackingProtectionPolicy.none => 'off',
      TrackingProtectionPolicy.strict => 'strict',
      _ => 'standard',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ubah level Shield?'),
        content: Text(
          'Ini perubahan privasi (Sensitive). Level menjadi "$level" di '
          'Gecko dan di privacy.xml, dan bisa di-rollback dari riwayat Agent.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ubah'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(fluxShieldControllerProvider.notifier)
          .applyLevel(level: level, confirmed: true);
    }
  }

  Future<void> _confirmRecording(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(enabled ? 'Nyalakan pencatatan?' : 'Matikan pencatatan?'),
        content: const Text(
          'Ini perubahan privasi (Sensitive). Statistik hanya disimpan di perangkat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ya'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(fluxShieldControllerProvider.notifier)
          .setRecording(enabled: enabled, confirmed: true);
    }
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats, required this.recording});

  final AsyncValue<TrackerStatisticsSummary> stats;
  final bool recording;

  @override
  Widget build(BuildContext context) {
    final numberFormat = NumberFormat.decimalPattern();
    return FluxGlassBackdrop(
      child: FluxGlassCard(
        child: stats.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Text('Statistik gagal dimuat: $error'),
          data: (summary) {
            if (!recording) {
              return const Text(
                'Pencatatan statistik sedang mati, jadi tidak ada angka baru. '
                'Nyalakan "Rekam statistik Shield" di bawah untuk mulai menghitung.',
              );
            }
            final since = summary.since;
            if (since == null) {
              return const Text(
                'Belum ada pelacak tercatat. Angka muncul setelah kamu browsing '
                'dan Gecko memblokir sesuatu.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.shield_outlined, size: 28),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${numberFormat.format(summary.total)} diblokir',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          'sejak ${DateFormat.yMMMd().format(since)} · '
                          '${numberFormat.format(summary.lastSevenDaysTotal)} dalam 7 hari terakhir',
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final entry in summary.lastSevenDays.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Icon(entry.key.icon, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Text(_categoryLabel(entry.key))),
                        Text(numberFormat.format(entry.value)),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
