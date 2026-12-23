import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:onde_esta_shared/models/space.dart';
import '../theme/app_theme.dart';

/// Planta 2D interativa. Em modo normal, tocar abre a divisão;
/// em modo de edição, permite mover, redimensionar e editar.
class FloorplanView extends StatefulWidget {
  final List<Space> spaces;
  final bool editMode;
  final String? highlightSpaceId;
  final void Function(Space space) onOpen;
  final void Function(Space space) onEdit;
  final Future<void> Function(Space space) onPersist;

  const FloorplanView({
    super.key,
    required this.spaces,
    required this.editMode,
    this.highlightSpaceId,
    required this.onOpen,
    required this.onEdit,
    required this.onPersist,
  });

  @override
  State<FloorplanView> createState() => _FloorplanViewState();
}

class _FloorplanViewState extends State<FloorplanView> {
  static const double _grid = 40.0;
  static const double _canvasW = 1200;
  static const double _canvasH = 800;

  final TransformationController _controller = TransformationController();
  bool _didFit = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Rect _contentBounds() {
    if (widget.spaces.isEmpty) {
      return const Rect.fromLTWH(0, 0, _canvasW, _canvasH);
    }
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final s in widget.spaces) {
      final x = s.posX * _grid;
      final y = s.posY * _grid;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + s.width * _grid);
      bottom = math.max(bottom, y + s.height * _grid);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        if (!_didFit && viewport.width > 0 && viewport.height > 0) {
          _didFit = true;
          final bounds = _contentBounds();
          final fitW = bounds.width + _grid * 2;
          final fitH = bounds.height + _grid * 2;
          const screenPadding = 16.0;
          final scale = math.min(
            1.0,
            math.min(
              (viewport.width - screenPadding * 2) / fitW,
              (viewport.height - screenPadding * 2) / fitH,
            ),
          );
          final centerX = bounds.center.dx;
          final centerY = bounds.center.dy;
          final tx = viewport.width / 2 - centerX * scale;
          final ty = viewport.height / 2 - centerY * scale;
          _controller.value = Matrix4.identity()
            ..translateByDouble(tx, ty, 0.0, 1.0)
            ..scaleByDouble(scale, scale, 1.0, 1.0);
        }
        return InteractiveViewer(
          transformationController: _controller,
          constrained: false,
          minScale: 0.01,
          maxScale: 5.0,
          boundaryMargin: const EdgeInsets.all(2000),
          child: SizedBox(
            width: _canvasW,
            height: _canvasH,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _GridPainter(grid: _grid)),
                ),
                for (final s in widget.spaces) _buildSpace(s),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSpace(Space s) {
    final highlight = widget.highlightSpaceId == s.id;
    return Positioned(
      left: s.posX * _grid,
      top: s.posY * _grid,
      width: s.width * _grid,
      height: s.height * _grid,
      child: GestureDetector(
        onTap: () => widget.editMode ? widget.onEdit(s) : widget.onOpen(s),
        onPanUpdate: widget.editMode
            ? (d) {
                setState(() {
                  s.posX = (s.posX + d.delta.dx / _grid).clamp(0, 200);
                  s.posY = (s.posY + d.delta.dy / _grid).clamp(0, 200);
                });
              }
            : null,
        onPanEnd: widget.editMode ? (_) => widget.onPersist(s) : null,
        child: Container(
          decoration: BoxDecoration(
            color: s.isCorredor ? const Color(0xFF14171F) : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: highlight ? AppColors.primary : AppColors.border,
              width: highlight ? 2 : 1,
            ),
            boxShadow: highlight
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      spreadRadius: 2,
                    )
                  ]
                : null,
          ),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      s.isCorredor
                          ? Icons.directions_walk
                          : Icons.meeting_room_outlined,
                      size: 20,
                      color: highlight
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.editMode)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    onPanUpdate: (d) {
                      setState(() {
                        s.width = (s.width + d.delta.dx / _grid).clamp(1, 50);
                        s.height = (s.height + d.delta.dy / _grid).clamp(1, 50);
                      });
                    },
                    onPanEnd: (_) => widget.onPersist(s),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(10),
                          bottomRight: Radius.circular(10),
                        ),
                      ),
                      child: const Icon(Icons.open_in_full,
                          size: 12, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  final double grid;

  _GridPainter({required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.4)
      ..strokeWidth = 0.5;

    for (double x = 0; x <= size.width; x += grid) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += grid) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.grid != grid;
}
