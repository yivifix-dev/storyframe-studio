import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/storyboard_models.dart';

enum SketchTool { pen, marker, arrow, rect, eraser }

class _Stroke {
  final SketchTool tool;
  final Color color;
  final double strokeWidth;
  final List<Offset> points; // Normalized 0..1 coordinates so canvas scales cleanly!

  const _Stroke({
    required this.tool,
    required this.color,
    required this.strokeWidth,
    required this.points,
  });
}

class SketchCanvasDialog extends StatefulWidget {
  final StoryScene scene;
  final int sceneNumber;

  const SketchCanvasDialog({
    super.key,
    required this.scene,
    required this.sceneNumber,
  });

  @override
  State<SketchCanvasDialog> createState() => _SketchCanvasDialogState();
}

class _SketchCanvasDialogState extends State<SketchCanvasDialog> {
  final List<_Stroke> _strokes = [];
  _Stroke? _activeStroke;

  SketchTool _tool = SketchTool.pen;
  Color _color = const Color(0xFF1C1917);
  double _brushSize = 3.5;
  bool _showThirds = true;
  bool _saving = false;

  static const List<Color> _inkPalette = [
    Color(0xFF1C1917), // Grafito
    Color(0xFF64748B), // Gris boceto
    Color(0xFFDC2626), // Rojo cámara
    Color(0xFF2563EB), // Azul trazo
    Color(0xFFD97706), // Ámbar foco
    Color(0xFF059669), // Verde guía
  ];

  AspectPreset get _preset => AspectPreset.fromCode(widget.scene.aspectRatio);

  void _startStroke(Offset localPos, Size boxSize) {
    final norm = Offset(
      (localPos.dx / boxSize.width).clamp(0.0, 1.0),
      (localPos.dy / boxSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activeStroke = _Stroke(
        tool: _tool,
        color: _tool == SketchTool.eraser ? const Color(0xFFFAF9F5) : _color,
        strokeWidth: _brushSize,
        points: [norm],
      );
    });
  }

  void _updateStroke(Offset localPos, Size boxSize) {
    if (_activeStroke == null) return;
    final norm = Offset(
      (localPos.dx / boxSize.width).clamp(0.0, 1.0),
      (localPos.dy / boxSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      if (_tool == SketchTool.arrow || _tool == SketchTool.rect) {
        _activeStroke = _Stroke(
          tool: _activeStroke!.tool,
          color: _activeStroke!.color,
          strokeWidth: _activeStroke!.strokeWidth,
          points: [_activeStroke!.points.first, norm],
        );
      } else {
        _activeStroke = _Stroke(
          tool: _activeStroke!.tool,
          color: _activeStroke!.color,
          strokeWidth: _activeStroke!.strokeWidth,
          points: [..._activeStroke!.points, norm],
        );
      }
    });
  }

  void _endStroke() {
    if (_activeStroke == null) return;
    setState(() {
      _strokes.add(_activeStroke!);
      _activeStroke = null;
    });
  }

  Future<void> _exportAndSave() async {
    setState(() => _saving = true);
    try {
      final w = _preset.canvasWidth.toDouble();
      final h = _preset.canvasHeight.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

      // Warm paper background
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0xFFFAF9F5),
      );

      _SketchPainter(strokes: _strokes, activeStroke: null)
          .paint(canvas, Size(w, h));

      final picture = recorder.endRecording();
      final img = await picture.toImage(w.toInt(), h.toInt());
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted) return;
      if (byteData != null) {
        Navigator.of(context).pop<Uint8List>(byteData.buffer.asUint8List());
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final numStr = widget.sceneNumber.toString().padLeft(2, '0');

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 720),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.draw_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Estudio de Boceto — Escena #$numStr (${_preset.label})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _saving ? null : _exportAndSave,
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check, size: 16),
                    label: const Text('Guardar boceto'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Toolbar
            Container(
              width: double.infinity,
              color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<SketchTool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                          value: SketchTool.pen,
                          icon: Icon(Icons.edit, size: 16),
                          label: Text('Lápiz')),
                      ButtonSegment(
                          value: SketchTool.marker,
                          icon: Icon(Icons.brush, size: 16),
                          label: Text('Sombra')),
                      ButtonSegment(
                          value: SketchTool.arrow,
                          icon: Icon(Icons.arrow_forward, size: 16),
                          label: Text('Flecha')),
                      ButtonSegment(
                          value: SketchTool.rect,
                          icon: Icon(Icons.crop_square, size: 16),
                          label: Text('Marco')),
                      ButtonSegment(
                          value: SketchTool.eraser,
                          icon: Icon(Icons.cleaning_services, size: 16),
                          label: Text('Borrar')),
                    ],
                    selected: {_tool},
                    onSelectionChanged: (s) => setState(() => _tool = s.first),
                  ),

                  // Ink palette
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _inkPalette.map((c) {
                      final selected = _color == c && _tool != SketchTool.eraser;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _color = c;
                          if (_tool == SketchTool.eraser) _tool = SketchTool.pen;
                        }),
                        child: Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? cs.primary : Colors.black26,
                              width: selected ? 3 : 1,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  // Brush thickness
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Grosor', style: TextStyle(fontSize: 12)),
                      SizedBox(
                        width: 96,
                        child: Slider(
                          min: 1.5,
                          max: 16,
                          value: _brushSize,
                          onChanged: (v) => setState(() => _brushSize = v),
                        ),
                      ),
                    ],
                  ),

                  FilterChip(
                    label: const Text('Tercios'),
                    selected: _showThirds,
                    onSelected: (v) => setState(() => _showThirds = v),
                  ),
                  IconButton(
                    tooltip: 'Deshacer',
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                    icon: const Icon(Icons.undo, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Limpiar lienzo',
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.clear()),
                    icon: Icon(Icons.delete_outline, size: 20, color: cs.error),
                  ),
                ],
              ),
            ),

            // Drawing Canvas Area
            Expanded(
              child: Container(
                width: double.infinity,
                color: cs.surfaceContainerLowest,
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: _preset.ratio,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final boxSize = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF9F5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: cs.outlineVariant, width: 1.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x22000000),
                                blurRadius: 16,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: GestureDetector(
                            onPanStart: (d) => _startStroke(d.localPosition, boxSize),
                            onPanUpdate: (d) => _updateStroke(d.localPosition, boxSize),
                            onPanEnd: (_) => _endStroke(),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  painter: _SketchPainter(
                                    strokes: _strokes,
                                    activeStroke: _activeStroke,
                                  ),
                                ),
                                if (_showThirds)
                                  IgnorePointer(
                                    child: CustomPaint(painter: _ThirdsOverlay()),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SketchPainter extends CustomPainter {
  final List<_Stroke> strokes;
  final _Stroke? activeStroke;

  _SketchPainter({required this.strokes, required this.activeStroke});

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...strokes, ?activeStroke];
    for (final s in all) {
      if (s.points.isEmpty) continue;
      final scaled =
          s.points.map((p) => Offset(p.dx * size.width, p.dy * size.height)).toList();
      final paint = Paint()
        ..color = s.tool == SketchTool.marker
            ? s.color.withValues(alpha: 0.28)
            : s.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s.tool == SketchTool.eraser
            ? s.strokeWidth * 3.5
            : (s.tool == SketchTool.marker ? s.strokeWidth * 3.8 : s.strokeWidth);

      if (s.tool == SketchTool.arrow && scaled.length >= 2) {
        final p1 = scaled.first;
        final p2 = scaled.last;
        canvas.drawLine(p1, p2, paint);
        final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
        final head = math.max(12.0, s.strokeWidth * 3.5);
        canvas.drawLine(
          p2,
          Offset(p2.dx - head * math.cos(angle - math.pi / 6),
              p2.dy - head * math.sin(angle - math.pi / 6)),
          paint,
        );
        canvas.drawLine(
          p2,
          Offset(p2.dx - head * math.cos(angle + math.pi / 6),
              p2.dy - head * math.sin(angle + math.pi / 6)),
          paint,
        );
      } else if (s.tool == SketchTool.rect && scaled.length >= 2) {
        canvas.drawRect(Rect.fromPoints(scaled.first, scaled.last), paint);
      } else if (scaled.length == 1) {
        canvas.drawCircle(
          scaled.first,
          paint.strokeWidth / 2,
          Paint()..color = paint.color,
        );
      } else {
        final path = Path()..moveTo(scaled.first.dx, scaled.first.dy);
        for (int i = 1; i < scaled.length; i++) {
          path.lineTo(scaled[i].dx, scaled[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) => true;
}

class _ThirdsOverlay extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x4D2563EB)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), p);
    canvas.drawLine(
        Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), p);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), p);
    canvas.drawLine(
        Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
