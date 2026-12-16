import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_config.dart';
import '../data/data_manager.dart' show DisplaySettings;
import '../l10n/app_strings.dart';
import '../models/seat_table.dart';
import '../models/table_geometry.dart';
import '../state/providers.dart';
import '../state/seating_controller.dart';
import '../widgets/grid_painter.dart';
import '../widgets/table_widget.dart';
import '../widgets/text_measure.dart';
import '../widgets/trash_can.dart';

class SeatingCanvas extends ConsumerWidget {
  const SeatingCanvas({
    super.key,
    required this.strings,
    required this.className,
    required this.onTableDeleted,
  });

  final AppStrings strings;
  final String className;

  /// Called after a desk was deleted by dragging it onto the trash can, so
  /// the caller can show a short confirmation message.
  final void Function(int seatCount) onTableDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(seatingControllerProvider);
    final settings = ref.watch(settingsControllerProvider).displaySettings;

    return LayoutBuilder(
      builder: (context, constraints) {
        double canvasWidth;
        double canvasHeight;
        if (constraints.maxWidth / constraints.maxHeight >
            AppConfig.dinA4Ratio) {
          canvasHeight = constraints.maxHeight;
          canvasWidth = canvasHeight * AppConfig.dinA4Ratio;
        } else {
          canvasWidth = constraints.maxWidth;
          canvasHeight = canvasWidth / AppConfig.dinA4Ratio;
        }
        controller.updateCanvasSize(canvasWidth, canvasHeight);
        final offsetX = (constraints.maxWidth - canvasWidth) / 2;
        final offsetY = (constraints.maxHeight - canvasHeight) / 2;

        final palette = PlanPalette.of(context);
        return Stack(
          children: [
            Container(color: palette.surround),
            Positioned(
              left: offsetX,
              top: offsetY,
              child: Container(
                width: canvasWidth,
                height: canvasHeight,
                decoration: BoxDecoration(
                  color: palette.paper,
                  border: Border.all(color: palette.paperBorder, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    if (settings.gridVisible)
                      CustomPaint(
                        painter: GridPainter(
                          gridSize: AppConfig.gridSize,
                          color: palette.grid,
                        ),
                        size: Size(canvasWidth, canvasHeight),
                      ),
                    ...controller.tables.map(
                      (table) => _DraggableTable(
                        key: ValueKey(table.id),
                        table: table,
                        constraints: BoxConstraints(
                          maxWidth: canvasWidth,
                          maxHeight: canvasHeight,
                        ),
                        controller: controller,
                        settings: settings,
                        strings: strings,
                        onTableDeleted: onTableDeleted,
                      ),
                    ),
                    if (controller.rotatingTableId != null)
                      _RotationOverlay(
                        table: controller.tables.firstWhere(
                          (t) => t.id == controller.rotatingTableId,
                        ),
                        canvasSize: Size(canvasWidth, canvasHeight),
                      ),
                    if (settings.trashCanEnabled)
                      TrashCan(canvasSize: Size(canvasWidth, canvasHeight)),
                    if (settings.classLabelVisible)
                      Positioned(
                        child: Container(
                          height: 33,
                          width: measureTextWidth(className, 20),
                          decoration: BoxDecoration(
                            color: palette.paper,
                            borderRadius: const BorderRadius.only(
                              bottomRight: Radius.circular(12),
                            ),
                            border: Border(
                              bottom: BorderSide(
                                color: palette.paperBorder,
                                width: 2,
                              ),
                              right: BorderSide(
                                color: palette.paperBorder,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                className,
                                style: const TextStyle(fontSize: 20),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DraggableTable extends StatefulWidget {
  const _DraggableTable({
    super.key,
    required this.table,
    required this.constraints,
    required this.controller,
    required this.settings,
    required this.strings,
    required this.onTableDeleted,
  });

  final SeatTable table;
  final BoxConstraints constraints;
  final SeatingController controller;
  final DisplaySettings settings;
  final AppStrings strings;
  final void Function(int seatCount) onTableDeleted;

  @override
  State<_DraggableTable> createState() => _DraggableTableState();
}

class _DraggableTableState extends State<_DraggableTable> {
  // Used to find the desk center on screen while rotating.
  final GlobalKey _tableKey = GlobalKey();

  // Pointer position of the previous drag event. Taken from the global
  // position because the local delta would be turned along with a
  // rotated desk.
  Offset _lastGlobal = Offset.zero;

  // Angle between the grab point and the desk's current rotation, so the
  // desk does not jump when the rotation starts.
  double _grabOffsetDeg = 0;

  SeatTable get table => widget.table;
  SeatingController get controller => widget.controller;

  Offset? _centerOnScreen() {
    final box = _tableKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  double _pointerAngleDeg(Offset globalPosition) {
    final center = _centerOnScreen();
    if (center == null) return 0;
    final v = globalPosition - center;
    return atan2(v.dy, v.dx) * 180 / pi;
  }

  // Move mode ---------------------------------------------------------------

  void _onMoveStart(DragStartDetails d) {
    _lastGlobal = d.globalPosition;
    controller.setDraggedTable(table.id);
  }

  void _onMoveUpdate(DragUpdateDetails d) {
    final delta = d.globalPosition - _lastGlobal;
    _lastGlobal = d.globalPosition;
    final newPosition = controller.clampPosition(table, table.position + delta);
    if (!controller.wouldOverlap(table, newPosition)) {
      controller.moveTable(table, newPosition);
    }
  }

  Future<void> _onMoveEnd(DragEndDetails _) async {
    final overTrash = controller.isOverTrashCan(
      table.position,
      Size(widget.constraints.maxWidth, widget.constraints.maxHeight),
      table,
      trashCanEnabled: widget.settings.trashCanEnabled,
    );
    if (overTrash) {
      final seatCount = table.seatCount;
      await controller.deleteTable(table.id);
      widget.onTableDeleted(seatCount);
    } else {
      controller.moveTable(table, controller.snapToGrid(table.position));
      await controller.persistTables();
    }
    controller.setDraggedTable(null);
  }

  // Rotate mode -------------------------------------------------------------

  void _onRotateStart(DragStartDetails d) {
    _grabOffsetDeg = _pointerAngleDeg(d.globalPosition) - table.rotation;
    controller.setRotatingTable(table.id);
  }

  void _onRotateUpdate(DragUpdateDetails d) {
    final target = _pointerAngleDeg(d.globalPosition) - _grabOffsetDeg;
    controller.rotateTableTo(table, target.round());
  }

  Future<void> _onRotateEnd() => controller.finishRotation();

  Future<void> _resetRotation() async {
    controller.setRotatingTable(table.id);
    controller.rotateTableTo(table, 0);
    await controller.finishRotation();
  }

  // -------------------------------------------------------------------------

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.strings.tableDeleteConfirmTitle(table.seatCount)),
        content: Text(widget.strings.tableDeleteConfirmBody(table.seatCount)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(widget.strings.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              controller.deleteTable(table.id);
            },
            child: Text(
              widget.strings.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final swap = controller.swapModeActive;
    final rotate = controller.rotateModeActive;
    final isRotating = controller.rotatingTableId == table.id;

    return Positioned(
      left: table.position.dx,
      top: table.position.dy,
      // The rotation sits outside the GestureDetector so that taps and
      // drags hit the *visible* (turned) desk, not its unrotated box.
      child: Transform.rotate(
        angle: TableGeometry.radians(table.rotation),
        child: MouseRegion(
          cursor: rotate
              ? (isRotating
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.grab)
              : MouseCursor.defer,
          child: GestureDetector(
            onPanStart: swap ? null : (rotate ? _onRotateStart : _onMoveStart),
            onPanUpdate: swap
                ? null
                : (rotate ? _onRotateUpdate : _onMoveUpdate),
            onPanEnd: swap
                ? null
                : (rotate ? (_) => _onRotateEnd() : _onMoveEnd),
            onPanCancel: rotate && isRotating ? _onRotateEnd : null,
            onDoubleTap: rotate ? _resetRotation : null,
            onLongPress: swap || rotate ? null : _confirmDelete,
            child: TableWidget(
              key: _tableKey,
              table: table,
              isDragging: controller.draggedTableId == table.id,
              swapModeActive: swap,
              rotateModeActive: rotate,
              isRotating: isRotating,
              firstSwapPickTableId: controller.firstSwapPickTableId,
              firstSwapPickSeatIndex: controller.firstSwapPickSeatIndex,
              onSeatTap: swap
                  ? (seatIndex) =>
                        controller.handleSeatTapForSwap(table.id, seatIndex)
                  : null,
              fixedSeatIndices: controller.fixedSeats
                  .where(
                    (f) => f.allowedSeats.any((p) => p['tableId'] == table.id),
                  )
                  .expand(
                    (f) => f.allowedSeats
                        .where((p) => p['tableId'] == table.id)
                        .map((p) => p['seatIndex'] as int),
                  )
                  .toSet(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while a desk is being turned: a 0-degree reference line, an arc
/// that sweeps from there to the current angle, and a badge with the
/// angle in whole degrees. Never receives pointer events.
class _RotationOverlay extends StatelessWidget {
  const _RotationOverlay({required this.table, required this.canvasSize});

  final SeatTable table;
  final Size canvasSize;

  @override
  Widget build(BuildContext context) {
    final center = TableGeometry.center(table);
    final bounds = TableGeometry.bounds(table);
    final radius = max(bounds.width, bounds.height) / 2 + 16;

    // Badge above the desk; below it when there is no room at the top.
    const badgeHeight = 26.0;
    const badgeWidth = 64.0;
    var badgeTop = bounds.top - badgeHeight - 8;
    if (badgeTop < 2) badgeTop = bounds.bottom + 8;
    final badgeLeft = (center.dx - badgeWidth / 2)
        .clamp(2.0, max(2.0, canvasSize.width - badgeWidth - 2))
        .toDouble();

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            CustomPaint(
              size: canvasSize,
              painter: _AnglePainter(
                center: center,
                radius: radius,
                degrees: table.rotation,
              ),
            ),
            Positioned(
              left: badgeLeft,
              top: badgeTop,
              width: badgeWidth,
              height: badgeHeight,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppConfig.rotateColor,
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  '${table.rotation}°',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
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

class _AnglePainter extends CustomPainter {
  const _AnglePainter({
    required this.center,
    required this.radius,
    required this.degrees,
  });

  final Offset center;
  final double radius;
  final int degrees;

  @override
  void paint(Canvas canvas, Size size) {
    const color = AppConfig.rotateColor;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Filled sector from 0 degrees to the current angle.
    canvas.drawArc(
      rect,
      0,
      TableGeometry.radians(degrees),
      true,
      Paint()..color = color.withValues(alpha: 0.12),
    );
    // Arc outline.
    canvas.drawArc(
      rect,
      0,
      TableGeometry.radians(degrees),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // 0-degree reference line (pointing right from the center).
    canvas.drawLine(
      center,
      center + Offset(radius + 8, 0),
      Paint()
        ..color = color.withValues(alpha: 0.6)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _AnglePainter old) =>
      old.center != center || old.radius != radius || old.degrees != degrees;
}
