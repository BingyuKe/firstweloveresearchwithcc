import 'package:flutter/material.dart';

class Journal {
  final String id;
  final String name;
  final String nameZh;
  final double impactFactor;
  final String category;
  final String homeUrl;
  final String color;

  Journal({
    required this.id,
    required this.name,
    required this.nameZh,
    required this.impactFactor,
    required this.category,
    required this.homeUrl,
    required this.color,
  });

  factory Journal.fromJson(Map<String, dynamic> json) {
    return Journal(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      nameZh: json['name_zh'] ?? '',
      impactFactor: (json['impact_factor'] ?? 0).toDouble(),
      category: json['category'] ?? '',
      homeUrl: json['home_url'] ?? '',
      color: json['color'] ?? '#457B9D',
    );
  }

  Color get colorValue {
    try {
      final hex = color.replaceAll('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return Colors.blue;
    }
  }
}
