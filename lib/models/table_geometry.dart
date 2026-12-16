import 'dart:math';
import 'dart:ui' show Offset, Rect;

import '../data/app_config.dart';
import 'seat_table.dart';

/// Geometry helpers for desks that can be rotated in whole degrees.
///
/// A desk's `position` is always the top-left corner of its *unrotated*
/// box; the rotation happens around the box center, so the center never
/// moves while a desk is being turned.
class TableGeometry {
  TableGeometry._();

  static double radians(int degrees) => degrees * pi / 180;

  /// Exact cos/sin for multiples of 90 degrees so that unrotated and
  /// quarter-turned desks behave exactly like before (no float noise).
  static (double, double) _cosSin(int degrees) {
    switch (((degrees % 360) + 360) % 360) {
      case 0:
        return (1.0, 0.0);
      case 90:
        return (0.0, 1.0);
      case 180:
        return (-1.0, 0.0);
      case 270:
        return (0.0, -1.0);
      default:
        final r = radians(degrees);
        return (cos(r), sin(r));
    }
  }

  static Offset center(SeatTable t, {Offset? position, String? direction}) {
    final pos = position ?? t.position;
    final dir = direction ?? t.direction;
    return Offset(
      pos.dx + AppConfig.tableWidth(t.seatCount, dir) / 2,
      pos.dy + AppConfig.tableHeight(t.seatCount, dir) / 2,
    );
  }

  /// The four corners of the (rotated) desk, clockwise from top-left.
  /// [grow] inflates the desk by that many pixels on every side.
  static List<Offset> corners(
    SeatTable t, {
    Offset? position,
    int? rotation,
    String? direction,
    double grow = 0,
  }) {
    final dir = direction ?? t.direction;
    final c = center(t, position: position, direction: dir);
    final hw = AppConfig.tableWidth(t.seatCount, dir) / 2 + grow;
    final hh = AppConfig.tableHeight(t.seatCount, dir) / 2 + grow;
    final (cs, sn) = _cosSin(rotation ?? t.rotation);
    Offset p(double x, double y) =>
        Offset(c.dx + x * cs - y * sn, c.dy + x * sn + y * cs);
    return [p(-hw, -hh), p(hw, -hh), p(hw, hh), p(-hw, hh)];
  }

  /// Axis-aligned bounding box of the (rotated) desk.
  static Rect bounds(
    SeatTable t, {
    Offset? position,
    int? rotation,
    String? direction,
  }) {
    final pos = position ?? t.position;
    final dir = direction ?? t.direction;
    final w = AppConfig.tableWidth(t.seatCount, dir);
    final h = AppConfig.tableHeight(t.seatCount, dir);
    final rot = rotation ?? t.rotation;
    if (rot % 180 == 0) return Rect.fromLTWH(pos.dx, pos.dy, w, h);
    final c = center(t, position: pos, direction: dir);
    final (cs, sn) = _cosSin(rot);
    final hx = cs.abs() * w / 2 + sn.abs() * h / 2;
    final hy = sn.abs() * w / 2 + cs.abs() * h / 2;
    return Rect.fromLTRB(c.dx - hx, c.dy - hy, c.dx + hx, c.dy + hy);
  }

  /// Separating-axis test for two convex quads. Touching counts as
  /// overlapping, like the old rectangle check did.
  static bool polygonsOverlap(List<Offset> a, List<Offset> b) {
    for (final poly in [a, b]) {
      for (int i = 0; i < 2; i++) {
        final e = poly[i + 1] - poly[i];
        final axis = Offset(-e.dy, e.dx);
        final (minA, maxA) = _project(a, axis);
        final (minB, maxB) = _project(b, axis);
        if (maxA < minB || maxB < minA) return false;
      }
    }
    return true;
  }

  static (double, double) _project(List<Offset> pts, Offset axis) {
    var lo = double.infinity;
    var hi = double.negativeInfinity;
    for (final p in pts) {
      final d = p.dx * axis.dx + p.dy * axis.dy;
      if (d < lo) lo = d;
      if (d > hi) hi = d;
    }
    return (lo, hi);
  }

  // Distances between desks ------------------------------------------------

  static Offset _closestOnSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return a;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
  }

  /// The two closest points of two convex quads (one on each), or null
  /// when the quads overlap (distance 0).
  static (Offset, Offset)? closestPoints(List<Offset> a, List<Offset> b) {
    if (polygonsOverlap(a, b)) return null;
    var best = double.infinity;
    Offset? pa;
    Offset? pb;
    void scan(List<Offset> from, List<Offset> to, bool fromIsA) {
      for (final v in from) {
        for (int i = 0; i < to.length; i++) {
          final c = _closestOnSegment(v, to[i], to[(i + 1) % to.length]);
          final d = (v - c).distance;
          if (d < best) {
            best = d;
            pa = fromIsA ? v : c;
            pb = fromIsA ? c : v;
          }
        }
      }
    }

    scan(a, b, true);
    scan(b, a, false);
    return (pa!, pb!);
  }

  /// Does the segment p-q cross the interior of the convex quad [poly]?
  /// (Cyrus-Beck clipping.)
  static bool segmentHitsPolygon(Offset p, Offset q, List<Offset> poly) {
    // Make sure the polygon is clockwise on screen (y down) so the inside
    // is on the right-hand side of every edge.
    var area = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final u = poly[i];
      final v = poly[(i + 1) % poly.length];
      area += u.dx * v.dy - v.dx * u.dy;
    }
    final pts = area >= 0 ? poly : poly.reversed.toList();
    final d = q - p;
    var t0 = 0.0;
    var t1 = 1.0;
    for (int i = 0; i < pts.length; i++) {
      final a = pts[i];
      final e = pts[(i + 1) % pts.length] - a;
      // Inside: cross(e, point - a) >= 0
      final side = e.dx * (p.dy - a.dy) - e.dy * (p.dx - a.dx);
      final slope = e.dx * d.dy - e.dy * d.dx;
      if (slope == 0) {
        if (side < 0) return false;
      } else {
        final t = -side / slope;
        if (slope > 0) {
          if (t > t0) t0 = t;
        } else {
          if (t < t1) t1 = t;
        }
        if (t0 > t1) return false;
      }
    }
    return true;
  }
}
