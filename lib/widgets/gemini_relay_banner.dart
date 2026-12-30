import 'package:flutter/material.dart';
import '../state/studio_controller.dart';

/// Persistent live banner displayed at the top of the workspace while the
/// Gemini App Automated Copy/Paste Relay Queue is running (or right after it finishes).
class GeminiRelayStatusBar extends StatelessWidget {
  final StudioController controller;

  const GeminiRelayStatusBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final relay = controller.geminiRelay;
    return AnimatedBuilder(
      animation: relay,
      builder: (context, _) {
        if (!relay.isActive && relay.statusMessage.isEmpty) {
          return const SizedBox.shrink();
        }
        final cs = Theme.of(context).colorScheme;
        final active = relay.isActive;
        final accent = active
            ? const Color(0xFF059669)
            : cs.primary;

        return Container(
          key: const Key('banner_gemini_relay_status'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            border: Border(
              bottom: BorderSide(color: accent.withValues(alpha: 0.45)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        active
                            ? (relay.autoListen
                                ? Icons.hearing_rounded
                                : Icons.pause_circle_outline)
                            : Icons.check_circle_outline,
                        size: 18,
                        color: accent,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          active
                              ? 'Cola Gemini App · ${relay.completedCount}/${relay.totalCount}'
                              : 'Cola Gemini App completada',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      if (active && relay.currentSceneLabel.isNotEmpty)
                        Text(
                          'Objetivo actual: ${relay.currentSceneLabel}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (active) ...[
                        FilterChip(
                          key: const Key('chip_relay_auto_listen'),
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            relay.autoListen
                                ? 'Auto-pegar ON'
                                : 'Auto-pegar OFF',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: relay.autoListen,
                          onSelected: relay.setAutoListen,
                        ),
                        FilledButton.icon(
                          key: const Key('btn_relay_paste_now'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: accent,
                          ),
                          onPressed: () async {
                            final ok = await relay.checkClipboardNow(
                              forceIgnoreDuplicate: true,
                            );
                            if (!ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'No hay ninguna imagen en el portapapeles aún. En Gemini haz clic derecho → "Copiar imagen" y vuelve a intentar.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.content_paste_go, size: 15),
                          label: const Text(
                            'Pegar imagen ahora',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('btn_relay_recopy'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              relay.recopyCurrentPrompt(openBrowser: false),
                          icon: const Icon(Icons.copy, size: 14),
                          label: const Text(
                            'Re-copiar prompt',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              relay.recopyCurrentPrompt(openBrowser: true),
                          icon: const Icon(Icons.open_in_new, size: 14),
                          label: const Text(
                            'Abrir Gemini',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        if (relay.currentIndex > 0)
                          IconButton(
                            tooltip: 'Escena anterior de la cola',
                            visualDensity: VisualDensity.compact,
                            onPressed: relay.previousScene,
                            icon: const Icon(Icons.skip_previous, size: 18),
                          ),
                        OutlinedButton.icon(
                          key: const Key('btn_relay_skip'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: relay.skipCurrentScene,
                          icon: const Icon(Icons.skip_next, size: 15),
                          label: const Text(
                            'Saltar',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton.icon(
                          key: const Key('btn_relay_stop'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: cs.error,
                          ),
                          onPressed: () => relay.stopQueue(),
                          icon: const Icon(Icons.stop_circle_outlined, size: 15),
                          label: const Text(
                            'Detener',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ] else
                        IconButton(
                          tooltip: 'Cerrar aviso',
                          visualDensity: VisualDensity.compact,
                          onPressed: relay.clearStatusBanner,
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ],
              ),
              if (relay.statusMessage.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  relay.statusMessage,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
