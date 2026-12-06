import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Xarita uchun "3D stiker" belgilar: narx pufakchasi + mashinaning o'z rangidagi hajmli rasmi.
/// PNG sifatida chiziladi va kalit bo'yicha keshlanadi (bir xil rang/narx qayta chizilmaydi).
class CarMarkerPainter {
  CarMarkerPainter._();

  static final Map<String, Uint8List> _cache = {};

  /// Mantiqiy o'lcham (dp). Haqiqiy piksel = o'lcham × pixelRatio.
  static const double width = 104;
  static const double height = 96;

  static Future<Uint8List> carPin({
    required String price,
    required Color carColor,
    required Color accent,
    required double pixelRatio,
    bool selected = false,
    bool approx = false,
  }) async {
    final key = 'car|$price|${carColor.toARGB32()}|${accent.toARGB32()}|$selected|$approx|$pixelRatio';
    final cached = _cache[key];
    if (cached != null) return cached;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);

    _drawPriceBubble(canvas, price, accent, selected, approx);
    _drawCar(canvas, const Offset(10, 44), carColor, selected);

    final bytes = await _toPng(recorder, width, height, pixelRatio);
    _cache[key] = bytes;
    return bytes;
  }

  /// Guruh (klaster) belgisi: nechta e'lon borligi.
  static Future<Uint8List> clusterPin({
    required int count,
    required Color accent,
    required double pixelRatio,
  }) async {
    final key = 'cluster|$count|${accent.toARGB32()}|$pixelRatio';
    final cached = _cache[key];
    if (cached != null) return cached;

    final label = count > 999 ? '999+' : '$count';
    final size = count < 10 ? 52.0 : (count < 100 ? 58.0 : 66.0);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);

    final c = Offset(size / 2, size / 2);
    final r = size / 2 - 4;
    // Tashqi yumshoq halqa
    canvas.drawCircle(c, r + 2, Paint()..color = accent.withValues(alpha: 0.25));
    canvas.drawCircle(
      c.translate(0, 2),
      r - 2,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      c,
      r - 3,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, c.dy - r),
          Offset(0, c.dy + r),
          [_lighten(accent, 0.18), _darken(accent, 0.12)],
        ),
    );
    canvas.drawCircle(
      c,
      r - 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
    _drawText(canvas, label, c, 15, Colors.white, FontWeight.w800);

    final bytes = await _toPng(recorder, size, size, pixelRatio);
    _cache[key] = bytes;
    return bytes;
  }

  /// Foydalanuvchi joyi: ko'k nuqta, oq chegara va yumshoq halqa.
  static Future<Uint8List> myLocationDot({required double pixelRatio}) async {
    final key = 'me|$pixelRatio';
    final cached = _cache[key];
    if (cached != null) return cached;

    const size = 34.0;
    const blue = Color(0xFF1E88E5);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);
    const c = Offset(size / 2, size / 2);
    canvas.drawCircle(c, 16, Paint()..color = blue.withValues(alpha: 0.18));
    canvas.drawCircle(
      c.translate(0, 1),
      9,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(c, 9, Paint()..color = Colors.white);
    canvas.drawCircle(c, 6.5, Paint()..color = blue);

    final bytes = await _toPng(recorder, size, size, pixelRatio);
    _cache[key] = bytes;
    return bytes;
  }

  // ---------------------------------------------------------------- chizish

  static void _drawPriceBubble(Canvas canvas, String price, Color accent, bool selected, bool approx) {
    final bg = selected ? accent : Colors.white;
    final fg = selected ? Colors.white : _darken(accent, 0.1);

    final tp = _layout(price, 13.5, fg, FontWeight.w800);
    final w = (tp.width + 20).clamp(44.0, width - 4);
    const h = 26.0;
    final left = (width - w) / 2;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(left, 3, w, h), const Radius.circular(13));

    final tail = Path()
      ..moveTo(width / 2 - 6, 3 + h - 1)
      ..lineTo(width / 2, 3 + h + 7)
      ..lineTo(width / 2 + 6, 3 + h - 1)
      ..close();

    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawRRect(rect.shift(const Offset(0, 2)), shadow);
    canvas.drawPath(tail.shift(const Offset(0, 2)), shadow);

    final fill = Paint()..color = bg;
    canvas.drawRRect(rect, fill);
    canvas.drawPath(tail, fill);

    if (!selected) {
      canvas.drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = accent.withValues(alpha: approx ? 0.25 : 0.45),
      );
    }

    tp.paint(canvas, Offset(width / 2 - tp.width / 2, 3 + h / 2 - tp.height / 2));
  }

  /// Yon tomondan, biroz yuqoridan ko'rinish — yaltiroq kuzov, oynalar, g'ildiraklar, soya.
  static void _drawCar(Canvas canvas, Offset o, Color color, bool selected) {
    const w = 84.0;

    // Yerdagi soya
    canvas.drawOval(
      Rect.fromLTWH(o.dx + 4, o.dy + 40, w - 8, 10),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    final body = Path()
      ..moveTo(o.dx + 3, o.dy + 36)
      ..quadraticBezierTo(o.dx + 1, o.dy + 26, o.dx + 6, o.dy + 22) // old bamper
      ..lineTo(o.dx + 22, o.dy + 18) // kapot
      ..quadraticBezierTo(o.dx + 30, o.dy + 7, o.dx + 38, o.dy + 6) // old oyna
      ..lineTo(o.dx + 58, o.dy + 6) // tom
      ..quadraticBezierTo(o.dx + 66, o.dy + 7, o.dx + 71, o.dy + 17) // orqa oyna
      ..lineTo(o.dx + 80, o.dy + 20) // bagaj
      ..quadraticBezierTo(o.dx + 84, o.dy + 27, o.dx + 82, o.dy + 36) // orqa bamper
      ..close();

    // Stiker uslubidagi oq chegara
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
    if (selected) {
      canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: 0.5),
      );
    }

    // Kuzov: yuqoridan yorug', pastdan qorong'i — hajm hissi
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, o.dy + 6),
          Offset(0, o.dy + 38),
          [_lighten(color, 0.35), _lighten(color, 0.05), color, _darken(color, 0.30)],
          [0, 0.35, 0.6, 1],
        ),
    );

    // Yon chiziq (eshik qirrasi)
    canvas.drawLine(
      Offset(o.dx + 8, o.dy + 27),
      Offset(o.dx + 79, o.dy + 27),
      Paint()
        ..strokeWidth = 1
        ..color = _darken(color, 0.25).withValues(alpha: 0.6),
    );

    // Oynalar (qoramtir shisha + yaltiroq chiziq)
    final glass = Path()
      ..moveTo(o.dx + 25, o.dy + 18)
      ..quadraticBezierTo(o.dx + 31, o.dy + 9.5, o.dx + 38.5, o.dy + 9)
      ..lineTo(o.dx + 57.5, o.dy + 9)
      ..quadraticBezierTo(o.dx + 63.5, o.dy + 10, o.dx + 67.5, o.dy + 18)
      ..close();
    canvas.drawPath(
      glass,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(o.dx + 25, o.dy + 9),
          Offset(o.dx + 67, o.dy + 18),
          [const Color(0xFF9FB8CC), const Color(0xFF2E3D4C), const Color(0xFF5C7286)],
          [0, 0.55, 1],
        ),
    );
    // Eshik ustuni
    canvas.drawLine(
      Offset(o.dx + 47, o.dy + 9),
      Offset(o.dx + 47, o.dy + 18),
      Paint()
        ..strokeWidth = 2
        ..color = _darken(color, 0.2),
    );
    // Shisha yaltirog'i
    canvas.drawLine(
      Offset(o.dx + 33, o.dy + 16),
      Offset(o.dx + 39, o.dy + 10.5),
      Paint()
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.7),
    );

    // Kuzov yaltirog'i (tom bo'ylab)
    canvas.drawLine(
      Offset(o.dx + 40, o.dy + 7.2),
      Offset(o.dx + 56, o.dy + 7.2),
      Paint()
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.drawLine(
      Offset(o.dx + 8, o.dy + 22.5),
      Offset(o.dx + 20, o.dy + 20),
      Paint()
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.45),
    );

    // Faralar
    canvas.drawOval(
      Rect.fromLTWH(o.dx + 3.5, o.dy + 23, 6, 4),
      Paint()..color = const Color(0xFFFFF3B0),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + 77.5, o.dy + 22, 4.5, 4), const Radius.circular(1.5)),
      Paint()..color = const Color(0xFFE53935),
    );

    // G'ildiraklar
    for (final x in [o.dx + 19.0, o.dx + 66.0]) {
      final c = Offset(x, o.dy + 36);
      canvas.drawCircle(c, 9, Paint()..color = Colors.white); // stiker chegarasi
      canvas.drawCircle(c, 7.5, Paint()..color = const Color(0xFF1E1E1E));
      canvas.drawCircle(
        c,
        4.2,
        Paint()
          ..shader = ui.Gradient.radial(c.translate(-1, -1), 4.2, [const Color(0xFFE0E0E0), const Color(0xFF8A8A8A)]),
      );
      canvas.drawCircle(c, 1.4, Paint()..color = const Color(0xFF555555));
    }
  }

  // --------------------------------------------------------------- yordamchi

  static TextPainter _layout(String text, double size, Color color, FontWeight weight) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight, letterSpacing: -0.2),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  static void _drawText(Canvas canvas, String text, Offset center, double size, Color color, FontWeight weight) {
    final tp = _layout(text, size, color, weight);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  static Future<Uint8List> _toPng(ui.PictureRecorder recorder, double w, double h, double ratio) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage((w * ratio).ceil(), (h * ratio).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return data!.buffer.asUint8List();
  }

  static Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  static Color _darken(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }
}

/// E'londagi "rang" matnini (Oq, Qora, Kumush, ...) haqiqiy rangga aylantiradi.
Color carColorFromName(String? name) {
  final n = (name ?? '').toLowerCase().replaceAll(RegExp("[ʻʼ'`‘’]"), '');
  bool has(List<String> keys) => keys.any(n.contains);

  if (has(['qora', 'black', 'черн', 'чёрн'])) return const Color(0xFF26292E);
  if (has(['kumush', 'silver', 'серебр', 'metallik', 'metalik'])) return const Color(0xFFB9C0C8);
  if (has(['kulrang', 'seriy', 'grey', 'gray', 'сер', 'asfalt', 'mokriy'])) return const Color(0xFF7D858F);
  if (has(['qizil', 'red', 'красн', 'vishn', 'вишн', 'bordo', 'бордо'])) return const Color(0xFFC62828);
  if (has(['kok', 'havorang', 'blue', 'син', 'голуб', 'moviy'])) return const Color(0xFF1E5AA8);
  if (has(['yashil', 'green', 'зел'])) return const Color(0xFF2E7D32);
  if (has(['sariq', 'yellow', 'желт', 'жёлт', 'oltin', 'gold'])) return const Color(0xFFF2B705);
  if (has(['jigar', 'brown', 'корич', 'shokolad'])) return const Color(0xFF6D4C41);
  if (has(['bej', 'беж', 'qaymoq', 'krem'])) return const Color(0xFFD9C7A3);
  if (has(['apelsin', 'orange', 'оранж', 'toq sariq'])) return const Color(0xFFEF6C00);
  if (has(['oq', 'white', 'бел', 'sut'])) return const Color(0xFFF4F5F7);
  // Rang yozilmagan — neytral kumush
  return const Color(0xFFB0B8C1);
}
