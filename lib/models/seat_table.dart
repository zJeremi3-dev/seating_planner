import 'package:material_ui/material_ui.dart';

/// A desk placed on the seating canvas.
///
/// A [SeatTable] has 1 or 2 seats ([seatCount]), a [position] on the grid,
/// and a [direction] that decides how a 2-seat desk is split
/// ("horizontal" -> side by side, "vertical" -> stacked).
///
/// [rotation] turns the whole desk clockwise around its center, in whole
/// degrees (0-359). [position] is the top-left of the *unrotated* box.
class SeatTable {
  String id;
  int seatCount;
  Offset position;
  List<String?> students;
  String direction;
  int rotation;

  SeatTable({
    required this.id,
    required this.seatCount,
    required this.position,
    this.direction = 'horizontal',
    this.rotation = 0,
  }) : students = List.filled(seatCount, null);

  Map<String, dynamic> toJson() => {
    'id': id,
    'seatCount': seatCount,
    'x': position.dx,
    'y': position.dy,
    'students': students,
    'direction': direction,
    'rotation': rotation,
  };

  static int _normalizeRotation(Object? raw) {
    if (raw is! num || !raw.isFinite) return 0;
    return ((raw.round() % 360) + 360) % 360;
  }

  factory SeatTable.fromJson(Map<String, dynamic> json) {
    final table = SeatTable(
      id: json['id'] as String,
      seatCount: json['seatCount'] as int,
      position: Offset(
        (json['x'] as num).toDouble(),
        (json['y'] as num).toDouble(),
      ),
      direction: json['direction'] as String? ?? 'horizontal',
      // Saves from before the rotation feature have no 'rotation' key:
      // they load as 0 degrees, so existing plans look exactly as before.
      rotation: _normalizeRotation(json['rotation']),
    );
    table.students = List<String?>.from(json['students'] as List);
    return table;
  }
}
