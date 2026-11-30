import 'package:flutter/material.dart';
import 'package:salamanca/features/map/models/map_building.dart';
import 'package:salamanca/features/map/widgets/building_sheet.dart'
    show categoryIcon;

class BuildingSearchDelegate extends SearchDelegate<MapBuilding?> {
  BuildingSearchDelegate(this.buildings)
      : super(searchFieldLabel: 'Поиск здания');

  final List<MapBuilding> buildings;

  static String _n(String s) => s.toLowerCase().replaceAll('ё', 'е');

  List<MapBuilding> _filter() {
    final q = _n(query.trim());
    if (q.isEmpty) return buildings;
    final words = q.split(RegExp(r'\s+'));
    return [
      for (final b in buildings)
        if (() {
          final hay = _n('${b.name} ${b.address} ${b.description} '
              '${b.category.label}');
          return words.every((w) => hay.contains(w));
        }())
          b,
    ];
  }

  @override
  List<Widget>? buildActions(BuildContext context) => [
        if (query.isNotEmpty)
          IconButton(
            tooltip: 'Очистить',
            icon: const Icon(Icons.close),
            onPressed: () => query = '',
          ),
      ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
        tooltip: 'Назад',
        icon: const Icon(Icons.arrow_back),
        onPressed: () => close(context, null),
      );

  Widget _list(BuildContext context) {
    final items = _filter();
    if (items.isEmpty) return const Center(child: Text('Ничего не найдено'));
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final b = items[i];
        return ListTile(
          leading: Icon(categoryIcon(b.category)),
          title: Text(b.name),
          subtitle: Text(b.address.isNotEmpty ? b.address : b.category.label),
          onTap: () => close(context, b),
        );
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) => _list(context);

  @override
  Widget buildSuggestions(BuildContext context) => _list(context);
}