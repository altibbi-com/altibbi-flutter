import 'package:flutter/material.dart';

class AltibbiThemeData {
  final Color primaryColor;
  final Color secondaryColor;
  final Color backgroundColor;
  final Color sentMessageBackgroundColor;
  final Color receivedMessageBackgroundColor;
  final TextStyle sentMessageTextStyle;
  final TextStyle receivedMessageTextStyle;
  final TextStyle inputTextStyle;
  final Color inputFillColor;
  final InputDecorationTheme? inputDecorationTheme;

  const AltibbiThemeData({
    this.primaryColor = const Color(0xFF1229D2),
    this.secondaryColor = const Color(0xFF0099D1),
    this.backgroundColor = Colors.white,
    this.sentMessageBackgroundColor = const Color(0xFF1229D2),
    this.receivedMessageBackgroundColor = Colors.white,
    this.sentMessageTextStyle = const TextStyle(color: Colors.white, fontSize: 16),
    this.receivedMessageTextStyle = const TextStyle(color: Colors.black87, fontSize: 16),
    this.inputTextStyle = const TextStyle(color: Colors.black),
    this.inputFillColor = const Color(0xFFF5F5F5),
    this.inputDecorationTheme,
  });
}
