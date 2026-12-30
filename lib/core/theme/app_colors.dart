import 'package:flutter/material.dart';

/// Smart Dairies colours. Every text colour passes WCAG AA (4.5:1) on the
/// background it is used on, so it stays readable outdoors.
class AppColors {
  AppColors._();

  static const green = Color(0xFF1B7F4C); // buttons, ticks, anything Margaret taps
  static const greenDark = Color(0xFF14613A);
  static const greenTint = Color(0xFFE8F5EE); // done steps, "Saved"
  static const milk = Color(0xFFFAF8F3); // screen background
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE7E2D8);
  static const track = Color(0xFFD9D3C7);
  static const ink = Color(0xFF1F2933); // text and numbers
  static const grey = Color(0xFF52606D); // labels and notes
  static const red = Color(0xFFC62828); // gaps, money missing
  static const redTint = Color(0xFFFDECEC);
  static const amber = Color(0xFF8A5300); // warnings
  static const amberTint = Color(0xFFFFF4E0);
  static const blue = Color(0xFF1565C0); // mala
  static const blueTint = Color(0xFFE7F0FB);
}
