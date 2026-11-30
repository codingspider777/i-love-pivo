import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/features/map/models/building_content.dart';

enum BuildingCategory {
  academic('Учебное здание'),
  dorm('Общежитие'),
  sport('Спорт'),
  food('Питание'),
  service('Инфраструктура');

  const BuildingCategory(this.label);
  final String label;

  static BuildingCategory parse(String? value) {
    return BuildingCategory.values.asNameMap()[value] ??
        BuildingCategory.service;
  }
}

class MapBuilding {
  const MapBuilding({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.description = '',
    this.address = '',
    this.category = BuildingCategory.service,
    this.content = const [],
    this.polygon,
    this.lat,
    this.lng,
  });

  final String id;
  final String name;
  final String description;
  final String address;
  final BuildingCategory category;
  final double x;
  final double y;
  final double width;
  final double height;
  final List<ContentBlock> content;
  final List<Offset>? polygon;
  final double? lat;
  final double? lng;

  bool get hasGeo => lat != null && lng != null;

  Rect get rect => Rect.fromLTWH(x, y, width, height);
  Offset get center => rect.center;

  factory MapBuilding.fromJson(Map<String, dynamic> json) => MapBuilding(
        id: json['id'] as String,
        name: json['name'] as String,
        description: (json['description'] as String?) ?? '',
        address: (json['address'] as String?) ?? '',
        category: BuildingCategory.parse(json['category'] as String?),
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
        content: (json['content'] as List<dynamic>?)
                ?.map((e) => ContentBlock.tryParse(e as Map<String, dynamic>))
                .whereType<ContentBlock>()
                .toList() ??
            [],
        polygon: (json['polygon'] as List<dynamic>?)
            ?.map((p) => Offset(
                  (p['x'] as num).toDouble(),
                  (p['y'] as num).toDouble(),
                ))
            .toList(),
        lat: (json['lat'] as num?)?.toDouble(),
        lng: (json['lng'] as num?)?.toDouble(),
      );
}

final buildingsProvider = FutureProvider<List<MapBuilding>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/buildings.json');
  final list = jsonDecode(raw) as List<dynamic>;
  return [
    for (final item in list) MapBuilding.fromJson(item as Map<String, dynamic>),
  ];
});

final buildingByIdProvider = Provider.family<MapBuilding?, String>((ref, id) {
  final list = ref.watch(buildingsProvider).value;
  return list?.where((b) => b.id == id).firstOrNull;
});