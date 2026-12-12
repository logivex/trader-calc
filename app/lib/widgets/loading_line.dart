import 'package:flutter/widgets.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// The loading state of docs/DESIGN.md section 8: a 1 px indeterminate accent
/// line, an accent mark that sweeps along an outline hairline from
/// inline-start to inline-end. Under reduced motion nothing moves: the whole
/// line is accent. It carries no text; [CalculatingNotice] adds the caption.
class LoadingLine extends StatefulWidget {
  const LoadingLine({super.key});

  @override
  State<LoadingLine> createState() => _LoadingLineState();
}

class _LoadingLineState extends State<LoadingLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: Metrics.loadingSweep);
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: SizedBox(
        height: Metrics.hairline,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(
            progress: _controller,
            track: c.outline,
            mark: c.accent,
            rtl: Directionality.of(context) == TextDirection.rtl,
            still: _still,
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.progress,
    required this.track,
    required this.mark,
    required this.rtl,
    required this.still,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color track;
  final Color mark;
  final bool rtl;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (still) {
      canvas.drawRect(Offset.zero & size, Paint()..color = mark);
      return;
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // The mark enters from the start edge and leaves at the end edge.
    final width = size.width * Metrics.loadingMark;
    final x = -width + progress.value * (size.width + width);
    canvas.drawRect(
      Rect.fromLTWH(x, 0, width, size.height),
      Paint()..color = mark,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.track != track ||
      old.mark != mark ||
      old.rtl != rtl ||
      old.still != still;
}

/// The caption of the loading state ('Calculating…', textDim) with the
/// [LoadingLine] under it, at the top of the results.
class CalculatingNotice extends StatelessWidget {
  const CalculatingNotice({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.xs),
          child: Semantics(
            liveRegion: true,
            child: Text(text, style: context.type.caption),
          ),
        ),
        const LoadingLine(),
        const SizedBox(height: Gap.sm),
      ],
    );
  }
}
