part of '../ui.dart';

abstract final class C {
  static const purple = Color(0xFF6D2BD9),
      ink = Color(0xFF1B1236),
      muted = Color(0xFF6B6485);
  static const bg = Color(0xFFF7F4FD),
      pale = Color(0xFFEFE8FC),
      border = Color(0xFFE5DCF9);
  static const green = Color(0xFF0CA277),
      red = Color(0xFFF13961),
      orange = Color(0xFFFF9C13),
      blue = Color(0xFF3B82F6);
}

const logoAsset = 'assets/images/a356b75a279e69.png';
const mapAsset = 'assets/images/ff5e8a649571ad.png';
const districtMapAsset = 'assets/images/b9e3cecd663f9e.png';
const roadMapAsset = 'assets/images/5cb8bd3f2f5897.png';
TextStyle tx(
    double size, {
      FontWeight weight = FontWeight.w400,
      Color color = C.ink,
    }) => TextStyle(
  fontFamily: 'Plus Jakarta Sans',
  fontSize: size,
  letterSpacing: 0,
  wordSpacing: 0,
  fontWeight: weight,
  color: color,
);

// Tokens measured from the exported rider SVG text and input layers.
abstract final class RiderC {
  static const ink = Color(0xFF1F1A33),
      muted = Color(0xFF7D7799),
      bg = Color(0xFFF6F4FB),
      border = Color(0xFFE3DCF5),
      pale = Color(0xFFEEE8FA);
}

TextStyle txRider(
    double size, {
      FontWeight weight = FontWeight.w400,
      Color color = RiderC.ink,
      double? height,
    }) => TextStyle(
  fontFamily: 'Inter',
  fontSize: size,
  letterSpacing: 0,
  wordSpacing: 0,
  fontWeight: weight,
  color: color,
  height: height,
);

