import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Bounded LRU cache for base64 `data:image/...` URIs.
/// Prevents re-running `base64Decode` and re-decoding PNG/JPEG textures on every
/// rebuild (e.g. while typing in text fields).
class _Base64ImageCache {
  static const int _maxEntries = 80;
  static final LinkedHashMap<String, MemoryImage> _cache =
      LinkedHashMap<String, MemoryImage>();

  static MemoryImage? resolve(String dataUrl) {
    final existing = _cache.remove(dataUrl);
    if (existing != null) {
      _cache[dataUrl] = existing;
      return existing;
    }
    final comma = dataUrl.indexOf(',');
    if (comma <= 0) return null;
    try {
      final bytes = base64Decode(dataUrl.substring(comma + 1));
      final provider = MemoryImage(bytes);
      _cache[dataUrl] = provider;
      if (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      return provider;
    } catch (_) {
      return null;
    }
  }
}

Color parseHexColor(String hex, {Color fallback = const Color(0xFF2563EB)}) {
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length == 6) {
    final val = int.tryParse('FF$cleaned', radix: 16);
    if (val != null) return Color(val);
  }
  return fallback;
}

/// Renders a scene's visual frame:
/// - `data:image/...` base64 drawings/uploads
/// - `https://...` Supabase Storage images
/// - `preset:<key>` hand-drawn storyboard starter sketches via CustomPainter
/// - Clean storyboard blank paper prompt otherwise
class SceneVisualFrame extends StatelessWidget {
  final String? imageUrl;
  final int sceneNumber;
  final String aspectCode;
  final bool showThirds;
  final BoxFit fit;
  final Color backgroundColor;

  const SceneVisualFrame({
    super.key,
    required this.imageUrl,
    required this.sceneNumber,
    required this.aspectCode,
    this.showThirds = false,
    this.fit = BoxFit.cover,
    this.backgroundColor = const Color(0xFFFAF9F5),
  });

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (imageUrl != null && imageUrl!.startsWith('data:image/')) {
      final provider = _Base64ImageCache.resolve(imageUrl!);
      if (provider != null) {
        content = Image(
          image: provider,
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );
      } else {
        content = _emptyPlaceholder();
      }
    } else if (imageUrl != null &&
        (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'))) {
      content = Image.network(
        imageUrl!,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => _emptyPlaceholder(),
      );
    } else if (imageUrl != null && imageUrl!.startsWith('preset:')) {
      final key = imageUrl!.substring('preset:'.length);
      content = CustomPaint(
        painter: _StarterSketchPainter(key),
        size: Size.infinite,
      );
    } else {
      content = _emptyPlaceholder();
    }

    return Container(
      color: backgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          content,
          if (showThirds)
            IgnorePointer(
              child: CustomPaint(painter: _RuleOfThirdsPainter()),
            ),
        ],
      ),
    );
  }

  Widget _emptyPlaceholder() {
    final numStr = sceneNumber.toString().padLeft(2, '0');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.brush_outlined, size: 28, color: Color(0xFF78716C)),
            const SizedBox(height: 6),
            Text(
              'Viñeta #$numStr ($aspectCode)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF44403C),
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Dibuja un boceto o sube una imagen',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Color(0xFF78716C)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen zoomable viewer for Character Turnaround / Model Sheets & References.
Future<void> showReferenceLightbox(
  BuildContext context, {
  required String title,
  required String imageUrl,
  String? subtitle,
}) async {
  await showDialog(
    context: context,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return Dialog(
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 760),
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.accessibility_new_outlined, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              style: TextStyle(
                                  fontSize: 12, color: cs.onSurfaceVariant),
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFFF3F3F1),
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 5.0,
                    child: Center(
                      child: SceneVisualFrame(
                        imageUrl: imageUrl,
                        sceneNumber: 1,
                        aspectCode: '16:9',
                        fit: BoxFit.contain,
                        backgroundColor: const Color(0xFFF3F3F1),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Usa la rueda del ratón o pellizca para hacer zoom y revisar cada vista del turnaround.',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _RuleOfThirdsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x552563EB)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 3, 0),
      Offset(size.width / 3, size.height),
      p,
    );
    canvas.drawLine(
      Offset(size.width * 2 / 3, 0),
      Offset(size.width * 2 / 3, size.height),
      p,
    );
    canvas.drawLine(
      Offset(0, size.height / 3),
      Offset(size.width, size.height / 3),
      p,
    );
    canvas.drawLine(
      Offset(0, size.height * 2 / 3),
      Offset(size.width, size.height * 2 / 3),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StarterSketchPainter extends CustomPainter {
  final String presetKey;

  _StarterSketchPainter(this.presetKey);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Warm storyboard sketch paper
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFAF9F5),
    );

    final ink = Paint()
      ..color = const Color(0xFF292524)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, w * 0.0045)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final softFill = Paint()
      ..color = const Color(0xFFE7E5DD)
      ..style = PaintingStyle.fill;

    final camRed = Paint()
      ..color = const Color(0xFFDC2626)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.8, w * 0.0055)
      ..strokeCap = StrokeCap.round;

    final accentBlue = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, w * 0.005);

    switch (presetKey) {
      case 'streetWide':
        // Horizon & perspective street
        canvas.drawLine(Offset(0, h * 0.60), Offset(w, h * 0.60),
            ink..color = const Color(0xFFA8A29E));
        ink.color = const Color(0xFF292524);

        final leftBldg = Path()
          ..moveTo(0, h * 0.14)
          ..lineTo(w * 0.24, h * 0.28)
          ..lineTo(w * 0.24, h * 0.85)
          ..lineTo(0, h * 0.94)
          ..close();
        canvas.drawPath(leftBldg, softFill);
        canvas.drawPath(leftBldg, ink);

        final rightBldg = Path()
          ..moveTo(w, h * 0.12)
          ..lineTo(w * 0.76, h * 0.28)
          ..lineTo(w * 0.76, h * 0.85)
          ..lineTo(w, h * 0.94)
          ..close();
        canvas.drawPath(rightBldg, softFill);
        canvas.drawPath(rightBldg, ink);

        // Perspective road
        canvas.drawLine(Offset(w * 0.36, h * 0.60), Offset(w * 0.14, h), ink);
        canvas.drawLine(Offset(w * 0.64, h * 0.60), Offset(w * 0.86, h), ink);

        // Distant sun/glow
        canvas.drawCircle(
          Offset(w * 0.50, h * 0.30),
          h * 0.10,
          Paint()..color = const Color(0xFFFEF3C7),
        );
        canvas.drawCircle(
          Offset(w * 0.50, h * 0.30),
          h * 0.10,
          Paint()
            ..color = const Color(0xFFD97706)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );

        // Elena silhouette left
        canvas.drawCircle(Offset(w * 0.31, h * 0.68), h * 0.04, ink);
        canvas.drawLine(
            Offset(w * 0.31, h * 0.72), Offset(w * 0.30, h * 0.88), ink);
        canvas.drawLine(
            Offset(w * 0.30, h * 0.88), Offset(w * 0.28, h * 0.97), ink);
        canvas.drawLine(
            Offset(w * 0.30, h * 0.88), Offset(w * 0.33, h * 0.97), ink);

        // Drone silhouette
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.42, h * 0.54),
            width: w * 0.055,
            height: h * 0.06,
          ),
          accentBlue,
        );

        // Push-in camera arrows
        _drawArrow(canvas, Offset(w * 0.43, h * 0.88), Offset(w * 0.48, h * 0.76), camRed);
        _drawArrow(canvas, Offset(w * 0.57, h * 0.88), Offset(w * 0.52, h * 0.76), camRed);
        break;

      case 'elenaCloseup':
        // Shoulders
        final shoulders = Path()
          ..moveTo(w * 0.15, h)
          ..quadraticBezierTo(w * 0.25, h * 0.70, w * 0.50, h * 0.70)
          ..quadraticBezierTo(w * 0.75, h * 0.70, w * 0.85, h)
          ..close();
        canvas.drawPath(shoulders, softFill);
        canvas.drawPath(shoulders, ink);

        // Head
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.50, h * 0.45),
            width: w * 0.38,
            height: h * 0.46,
          ),
          Paint()..color = const Color(0xFFFAF9F5),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.50, h * 0.45),
            width: w * 0.38,
            height: h * 0.46,
          ),
          ink,
        );

        // Hair cap
        final hair = Path()
          ..moveTo(w * 0.31, h * 0.44)
          ..quadraticBezierTo(w * 0.33, h * 0.15, w * 0.50, h * 0.16)
          ..quadraticBezierTo(w * 0.68, h * 0.16, w * 0.69, h * 0.45)
          ..quadraticBezierTo(w * 0.52, h * 0.28, w * 0.31, h * 0.44);
        canvas.drawPath(hair, Paint()..color = const Color(0xFF44403C));

        // Brows & Eyes
        canvas.drawLine(Offset(w * 0.38, h * 0.40), Offset(w * 0.47, h * 0.42), ink);
        canvas.drawLine(Offset(w * 0.62, h * 0.40), Offset(w * 0.53, h * 0.42), ink);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(w * 0.42, h * 0.46), width: w * 0.08, height: h * 0.045),
          ink,
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(w * 0.58, h * 0.46), width: w * 0.08, height: h * 0.045),
          ink,
        );
        canvas.drawCircle(Offset(w * 0.43, h * 0.46), w * 0.014, Paint()..color = const Color(0xFF1C1917));
        canvas.drawCircle(Offset(w * 0.57, h * 0.46), w * 0.014, Paint()..color = const Color(0xFF1C1917));

        // Mouth
        canvas.drawLine(Offset(w * 0.44, h * 0.59), Offset(w * 0.56, h * 0.59), ink);

        // Camera focus indicator
        _drawArrow(canvas, Offset(w * 0.84, h * 0.36), Offset(w * 0.72, h * 0.42), camRed);
        break;

      case 'packageDetail':
        // Capsule body
        final capRect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.50, h * 0.44), width: w * 0.34, height: h * 0.48),
          Radius.circular(w * 0.06),
        );
        canvas.drawRRect(capRect, softFill);
        canvas.drawRRect(capRect, ink);

        // Glowing blue core
        final coreRect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.50, h * 0.44), width: w * 0.22, height: h * 0.22),
          Radius.circular(w * 0.03),
        );
        canvas.drawRRect(coreRect, Paint()..color = const Color(0xFFBFDBFE));
        canvas.drawRRect(coreRect, accentBlue);
        canvas.drawCircle(Offset(w * 0.50, h * 0.44), w * 0.06, accentBlue);

        // Hands holding bottom
        final hands = Path()
          ..moveTo(w * 0.20, h)
          ..lineTo(w * 0.30, h * 0.68)
          ..lineTo(w * 0.70, h * 0.68)
          ..lineTo(w * 0.80, h);
        canvas.drawPath(hands, ink);

        // Tilt up arrow
        _drawArrow(canvas, Offset(w * 0.85, h * 0.74), Offset(w * 0.85, h * 0.26), camRed);
        break;

      case 'droneScan':
        // Scan beam cone
        final cone = Path()
          ..moveTo(w * 0.46, h * 0.48)
          ..lineTo(w * 0.24, h * 0.96)
          ..lineTo(w * 0.76, h * 0.96)
          ..lineTo(w * 0.54, h * 0.48)
          ..close();
        canvas.drawPath(cone, Paint()..color = const Color(0x282563EB));
        canvas.drawPath(cone, accentBlue);

        // Drone body
        final body = Rect.fromCenter(
          center: Offset(w * 0.50, h * 0.38),
          width: w * 0.34,
          height: h * 0.28,
        );
        canvas.drawOval(body, softFill);
        canvas.drawOval(body, ink);
        canvas.drawCircle(Offset(w * 0.50, h * 0.38), h * 0.08, Paint()..color = const Color(0xFFDBEAFE));
        canvas.drawCircle(Offset(w * 0.50, h * 0.38), h * 0.08, accentBlue);
        canvas.drawCircle(Offset(w * 0.50, h * 0.38), h * 0.03, Paint()..color = const Color(0xFF2563EB));

        // Rotors
        canvas.drawLine(Offset(w * 0.33, h * 0.36), Offset(w * 0.20, h * 0.31), ink);
        canvas.drawLine(Offset(w * 0.67, h * 0.36), Offset(w * 0.80, h * 0.31), ink);

        // Pan arrow
        _drawArrow(canvas, Offset(w * 0.16, h * 0.76), Offset(w * 0.84, h * 0.76), camRed);
        break;

      case 'mateoMeet':
        // Rooftop parapet & buildings
        canvas.drawLine(Offset(0, h * 0.70), Offset(w, h * 0.70), ink);
        canvas.drawRect(Rect.fromLTWH(w * 0.06, h * 0.38, w * 0.12, h * 0.32), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.06, h * 0.38, w * 0.12, h * 0.32), ink);
        canvas.drawRect(Rect.fromLTWH(w * 0.78, h * 0.30, w * 0.14, h * 0.40), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.78, h * 0.30, w * 0.14, h * 0.40), ink);

        // Over-the-shoulder Elena (left dark silhouette)
        canvas.drawCircle(Offset(w * 0.28, h * 0.48), h * 0.10, Paint()..color = const Color(0xFF44403C));
        final elenaShoulder = Path()
          ..moveTo(w * 0.14, h)
          ..quadraticBezierTo(w * 0.24, h * 0.58, w * 0.40, h)
          ..close();
        canvas.drawPath(elenaShoulder, Paint()..color = const Color(0xFF57534E));

        // Mateo facing right
        canvas.drawCircle(Offset(w * 0.66, h * 0.44), h * 0.09, Paint()..color = const Color(0xFFFAF9F5));
        canvas.drawCircle(Offset(w * 0.66, h * 0.44), h * 0.09, ink);
        final mateoBody = Path()
          ..moveTo(w * 0.56, h)
          ..quadraticBezierTo(w * 0.66, h * 0.55, w * 0.76, h)
          ..close();
        canvas.drawPath(mateoBody, softFill);
        canvas.drawPath(mateoBody, ink);

        // Extended hand + sightline
        canvas.drawLine(Offset(w * 0.59, h * 0.68), Offset(w * 0.48, h * 0.66), ink);
        canvas.drawLine(Offset(w * 0.35, h * 0.46), Offset(w * 0.59, h * 0.44), camRed);
        break;

      case 'rooftopEscape':
      default:
        // Left & right rooftop ledges
        canvas.drawRect(Rect.fromLTWH(0, h * 0.68, w * 0.34, h * 0.32), softFill);
        canvas.drawRect(Rect.fromLTWH(0, h * 0.68, w * 0.34, h * 0.32), ink);
        canvas.drawRect(Rect.fromLTWH(w * 0.66, h * 0.62, w * 0.34, h * 0.38), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.66, h * 0.62, w * 0.34, h * 0.38), ink);

        // Huge moon
        canvas.drawCircle(
          Offset(w * 0.50, h * 0.42),
          h * 0.24,
          Paint()..color = const Color(0xFFFEF3C7),
        );
        canvas.drawCircle(
          Offset(w * 0.50, h * 0.42),
          h * 0.24,
          Paint()
            ..color = const Color(0xFFD97706)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );

        // Jump trajectory arc
        final arc = Path()
          ..moveTo(w * 0.28, h * 0.62)
          ..quadraticBezierTo(w * 0.50, h * 0.14, w * 0.70, h * 0.56);
        canvas.drawPath(arc, camRed);

        // Mid-air silhouette
        canvas.drawCircle(Offset(w * 0.50, h * 0.36), h * 0.045, Paint()..color = const Color(0xFF292524));
        canvas.drawLine(Offset(w * 0.50, h * 0.40), Offset(w * 0.47, h * 0.54), ink);
        canvas.drawLine(Offset(w * 0.49, h * 0.44), Offset(w * 0.54, h * 0.40), ink);
        canvas.drawLine(Offset(w * 0.47, h * 0.54), Offset(w * 0.52, h * 0.62), ink);
        canvas.drawLine(Offset(w * 0.47, h * 0.54), Offset(w * 0.43, h * 0.60), ink);
        break;
    }
  }

  void _drawArrow(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    canvas.drawLine(p1, p2, paint);
    final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
    const headLen = 10.0;
    canvas.drawLine(
      p2,
      Offset(
        p2.dx - headLen * math.cos(angle - math.pi / 6),
        p2.dy - headLen * math.sin(angle - math.pi / 6),
      ),
      paint,
    );
    canvas.drawLine(
      p2,
      Offset(
        p2.dx - headLen * math.cos(angle + math.pi / 6),
        p2.dy - headLen * math.sin(angle + math.pi / 6),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _StarterSketchPainter oldDelegate) =>
      oldDelegate.presetKey != presetKey;
}
