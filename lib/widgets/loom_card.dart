import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/utils/duration_format.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// One loom: name (+ Running badge), elapsed time, Start/Pause and ⋯.
class LoomCard extends ConsumerWidget {
  const LoomCard({super.key, required this.loom, required this.onMore});

  final Loom loom;

  /// Opens the actions for this loom (rename, reset, delete).
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only a running card listens to the ticker, so paused cards never
    // rebuild and the ticker stops when nothing is running.
    final elapsed = loom.isRunning
        ? loom.elapsedAt(
            ref.watch(tickerProvider).value ?? ref.watch(clockProvider)(),
          )
        : loom.accumulated;

    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final notifier = ref.read(loomsProvider.notifier);

    return ShadCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
      border: loom.isRunning
          ? ShadBorder.all(color: colors.ring, width: 2)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        loom.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.p.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                    if (loom.isRunning) ...[
                      const SizedBox(width: 8),
                      const _RunningBadge(),
                    ],
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'More',
                child: ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.ellipsis),
                  iconSize: 18,
                  width: 40,
                  height: 40,
                  foregroundColor: colors.mutedForeground,
                  onPressed: onMore,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatElapsed(elapsed),
                    style: TextStyle(
                      fontFamily: kDefaultFontFamilyMono,
                      fontSize: 38,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -1.5,
                      height: 1.1,
                      // Fixed-width digits, so the time doesn't jiggle.
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: loom.isRunning
                          ? colors.foreground
                          : colors.mutedForeground,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: loom.isRunning ? 'Pause' : 'Start',
                child: loom.isRunning
                    ? ShadIconButton.outline(
                        icon: const Icon(LucideIcons.pause),
                        iconSize: 18,
                        width: 44,
                        height: 44,
                        onPressed: () => notifier.pause(loom.id),
                      )
                    : ShadIconButton(
                        icon: const Icon(LucideIcons.play),
                        iconSize: 18,
                        width: 44,
                        height: 44,
                        onPressed: () => notifier.start(loom.id),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RunningBadge extends StatelessWidget {
  const _RunningBadge();

  static const _green = Color(0xFF16A34A);

  @override
  Widget build(BuildContext context) {
    return ShadBadge.secondary(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: _green,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          const Text('Running'),
        ],
      ),
    );
  }
}
