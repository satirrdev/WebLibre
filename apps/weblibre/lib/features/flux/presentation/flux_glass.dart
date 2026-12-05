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
import 'dart:ui';

import 'package:flutter/material.dart';

/// Liquid Glass surface for Flux screens (PRD §6).
///
/// Real glass needs three things a plain translucent container does
/// not have: something colourful behind it to refract, a backdrop
/// blur, and light behaviour — a bright top edge and a soft specular
/// sheen that fades diagonally. [FluxGlassBackdrop] provides the
/// colourful layer; [FluxGlassCard] provides the glass itself. Used
/// on hero surfaces only (agent preview, proposal, shield summary):
/// backdrop blur is GPU work, and Flux must stay smooth on
/// entry-level phones.
class FluxGlassBackdrop extends StatelessWidget {
  const FluxGlassBackdrop({super.key, required this.child, this.radius = 28});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  scheme.primary.withValues(alpha: 0.55),
                  scheme.tertiary.withValues(alpha: 0.35),
                  scheme.secondary.withValues(alpha: 0.45),
                ]
              : [
                  scheme.primaryContainer,
                  scheme.tertiaryContainer,
                  scheme.secondaryContainer,
                ],
        ),
      ),
      child: child,
    );
  }
}

class FluxGlassCard extends StatelessWidget {
  const FluxGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.blur = 18,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.surface.withValues(alpha: dark ? 0.38 : 0.45),
                scheme.surface.withValues(alpha: dark ? 0.18 : 0.25),
              ],
            ),
            border: Border.all(
              color: (dark ? Colors.white : scheme.outline)
                  .withValues(alpha: dark ? 0.28 : 0.25),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.35 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Specular sheen: a soft light pool in the top-left
              // corner, the detail that makes glass read as glass.
              Positioned(
                top: -30,
                left: -20,
                child: IgnorePointer(
                  child: Container(
                    width: 140,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: dark ? 0.20 : 0.35),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
