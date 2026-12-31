import 'package:flutter/material.dart';

import '../services/blender_render_service.dart';
import '../state/studio_controller.dart';

/// Live progress banner shown across all tabs while Blender renders
/// a preview PNG, scene clip MP4, or full episode MP4, with Pause/Resume/Cancel.
class BlenderRenderProgressBanner extends StatelessWidget {
  final StudioController controller;

  const BlenderRenderProgressBanner({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final service = controller.blenderService;
    final p = service.progress;
    if (!p.active) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPaused = p.isPaused;
    final accent = isPaused ? const Color(0xFFD97706) : const Color(0xFFEA580C);
    final bgColor = isPaused
        ? (isDark ? const Color(0xFF2B2112) : const Color(0xFFFFFBEB))
        : (isDark ? const Color(0xFF291811) : const Color(0xFFFFF7ED));
    final borderColor = accent.withValues(alpha: 0.42);

    final frac = p.fraction;
    final pctLabel = frac != null ? '${p.percent}%' : '...';
    final elapsedStr = BlenderRenderProgress.formatClock(p.activeElapsedSeconds);
    final etaSec = p.etaSeconds;
    final etaStr = isPaused
        ? 'En pausa'
        : (etaSec != null
            ? '~${BlenderRenderProgress.formatClock(etaSec)} restante'
            : 'Calculando ETA...');

    return Container(
      key: const Key('blender_render_progress_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(bottom: BorderSide(color: borderColor, width: 1.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Left: Status icon + Title + Live Scene/Frame details
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isPaused)
                    Icon(Icons.pause_circle_filled, size: 22, color: accent)
                  else
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: accent,
                      ),
                    ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'Blender 3D · ${p.jobTitle}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                isPaused
                                    ? 'PAUSADO · CPU libre · $pctLabel'
                                    : pctLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          p.stageLabel,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Right: Timers + Pause/Resume + Cancel buttons
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surface
                          .withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer_outlined, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '$elapsedStr  ·  $etaStr',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (service.canPauseResume)
                    isPaused
                        ? FilledButton.icon(
                            key: const Key('btn_blender_resume_render'),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: p.isCancelling
                                ? null
                                : () => service.resumeRender(),
                            icon: const Icon(Icons.play_arrow, size: 16),
                            label: const Text(
                              'Reanudar',
                              style: TextStyle(fontSize: 12),
                            ),
                          )
                        : OutlinedButton.icon(
                            key: const Key('btn_blender_pause_render'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB45309),
                              side: const BorderSide(
                                color: Color(0xFFD97706),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: p.isCancelling
                                ? null
                                : () => service.pauseRender(),
                            icon: const Icon(Icons.pause, size: 16),
                            label: const Text(
                              'Pausar',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                  OutlinedButton.icon(
                    key: const Key('btn_blender_cancel_render'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFEF4444)),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: p.isCancelling
                        ? null
                        : () => service.cancelRender(),
                    icon: const Icon(Icons.stop_circle_outlined, size: 15),
                    label: Text(
                      p.isCancelling ? 'Cancelando...' : 'Cancelar',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: frac,
              minHeight: 7,
              backgroundColor: accent.withValues(alpha: 0.16),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
        ],
      ),
    );
  }
}
