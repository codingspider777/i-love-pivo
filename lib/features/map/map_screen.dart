import 'package:salamanca/features/calendar/planner_app_bar.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:xml/xml.dart';
import 'package:salamanca/features/map/models/map_building.dart';
import 'package:salamanca/features/map/widgets/building_search.dart';
import 'package:salamanca/features/map/widgets/building_sheet.dart'; // даёт categoryIcon
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/shared/widgets/app_choice_chip.dart';

const double kMapSize = 1500;
const double kLabelsMinScale = 1.4;
const double kHitSlop = 10;
const double kMaxScale = 8.0;

const Rect kMapContent = Rect.fromLTWH(0, 0, kMapSize, kMapSize);

const double kTopInset = 52;

// ---------------------------------------------------------------------------
// Разбор SVG (один раз для всех провайдеров)
// ---------------------------------------------------------------------------

/// SVG читается и парсится ОДИН раз: контуры всех элементов с id и здания с
/// высотой (data-h). Раньше парсинг выполнялся дважды.
final _mapGeometryProvider =
    FutureProvider<(Map<String, Path>, List<BuildingShape>)>((ref) async {
      try {
        final raw = await rootBundle.loadString(
          'assets/images/main_map_light.svg',
        );
        final doc = XmlDocument.parse(raw);
        final m = _viewMatrix(doc.rootElement);

        final shapes = <String, Path>{};
        final buildings = <BuildingShape>[];
        for (final e in doc.descendants.whereType<XmlElement>()) {
          final id = e.getAttribute('id');
          if (id == null) continue;
          final p = _elementPath(e);
          if (p == null) continue;
          final path = p.transform(m.storage);
          shapes[id] = path;

          final h = double.tryParse(e.getAttribute('data-h') ?? '');
          if (h != null &&
              (id.startsWith('building_') || id.startsWith('link_'))) {
            buildings.add(BuildingShape(id, path, h));
          }
        }
        return (shapes, buildings);
      } catch (_) {
        return (const <String, Path>{}, const <BuildingShape>[]);
      }
    });

final buildingShapesProvider = FutureProvider<Map<String, Path>>(
  (ref) async => (await ref.watch(_mapGeometryProvider.future)).$1,
);

final svgBuildingsProvider = FutureProvider<List<BuildingShape>>(
  (ref) async => (await ref.watch(_mapGeometryProvider.future)).$2,
);

/// Матрица «координаты SVG -> координаты карты 1500×1500».
Matrix4 _viewMatrix(XmlElement svg) {
  double vx = 0, vy = 0, vw = kMapSize, vh = kMapSize;
  final vb = (svg.getAttribute('viewBox') ?? '')
      .trim()
      .split(RegExp(r'[\s,]+'))
      .map(double.tryParse)
      .toList();
  if (vb.length == 4 && vb.every((e) => e != null)) {
    vx = vb[0]!;
    vy = vb[1]!;
    vw = vb[2]!;
    vh = vb[3]!;
  }
  final k = math.min(kMapSize / vw, kMapSize / vh);

  return Matrix4.translationValues(
        (kMapSize - vw * k) / 2,
        (kMapSize - vh * k) / 2,
        0,
      )
      .multiplied(Matrix4.diagonal3Values(k, k, 1.0))
      .multiplied(Matrix4.translationValues(-vx, -vy, 0));
}

Path? _elementPath(XmlElement e) {
  final own = _shapePath(e);
  if (own != null) return own;
  final combined = Path();
  var any = false;
  for (final c in e.descendants.whereType<XmlElement>()) {
    final p = _shapePath(c);
    if (p != null) {
      combined.addPath(p, Offset.zero);
      any = true;
    }
  }
  return any ? combined : null;
}

Path? _shapePath(XmlElement e) {
  double n(String a) => double.tryParse(e.getAttribute(a) ?? '') ?? 0;
  switch (e.name.local) {
    case 'path':
      final d = e.getAttribute('d');
      if (d == null) return null;
      final path = parseSvgPathData(d);
      if (e.getAttribute('fill-rule') == 'evenodd') {
        path.fillType = PathFillType.evenOdd;
      }
      return path;
    case 'polygon':
    case 'polyline':
      final nums = (e.getAttribute('points') ?? '')
          .trim()
          .split(RegExp(r'[\s,]+'))
          .map(double.tryParse)
          .whereType<double>()
          .toList();
      if (nums.length < 6) return null;
      return Path()..addPolygon([
        for (var i = 0; i + 1 < nums.length; i += 2)
          Offset(nums[i], nums[i + 1]),
      ], true);
    case 'rect':
      return Path()
        ..addRect(Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')));
  }
  return null;
}

// ---------------------------------------------------------------------------
// Здания в 3D: основание + приподнятая крыша
// ---------------------------------------------------------------------------

/// Здание из SVG: основание и высота (атрибут data-h).
class BuildingShape {
  const BuildingShape(this.id, this.base, this.height);

  final String id;
  final Path base;
  final double height;

  /// На сколько крыша приподнята над основанием (как в SVG).
  Offset get lift => Offset(-0.35 * height, -height);
}

/// Основание + крыша + «заметённый» объём (для касаний и подсветки стен).
class _Lifted {
  _Lifted(this.base, this.lift)
    : roof = base.shift(lift),
      hit = _sweep(base, lift);

  final Path base;
  final Offset lift;
  final Path roof;
  final Path hit;

  // Считаются один раз (раньше getBounds() вызывался на каждый кадр
  // для каждого здания — главная причина лагов карты).
  late final Rect roofBounds = roof.getBounds();
  late final Offset anchor = roofBounds.center;
}

Path _sweep(Path base, Offset lift) {
  var result = base;
  for (var i = 1; i <= 4; i++) {
    result = Path.combine(
      PathOperation.union,
      result,
      base.shift(lift * (i / 4)),
    );
  }
  return result;
}

/// Сопоставляет здание из JSON со зданием в SVG по положению и размеру.
Map<String, _Lifted> _matchBuildings(
  List<MapBuilding> all,
  List<BuildingShape> svg,
) {
  final result = <String, _Lifted>{};
  for (final b in all) {
    BuildingShape? best;
    var bestScore = double.infinity;
    for (final s in svg) {
      final r = s.base.getBounds();
      final score =
          (r.center - b.center).distance +
          (r.width - b.width).abs() +
          (r.height - b.height).abs();
      if (score < bestScore) {
        bestScore = score;
        best = s;
      }
    }
    if (best == null || bestScore > 150) {
      continue; // не нашли — старое поведение
    }
    final poly = b.polygon;
    final base = (poly != null && poly.isNotEmpty)
        ? (Path()..addPolygon(poly, true))
        : best.base;
    result[b.id] = _Lifted(base, best.lift);
  }
  return result;
}

// ---------------------------------------------------------------------------
// Экран
// ---------------------------------------------------------------------------

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({
    super.key,
    this.focusBuildingId,
    this.selectionMode = false,
  });

  final String? focusBuildingId;
  final bool selectionMode;

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen>
    with SingleTickerProviderStateMixin {
  final TransformationController _controller = TransformationController();
  late final AnimationController _anim;
  VoidCallback? _animListener;

  Size _viewport = Size.zero;
  double _fitScale = 0.5;
  String? _selectedId;
  Map<String, Path> _shapes = const {};
  bool _isInitialized = false;

  // Сопоставление «здание из JSON -> здание в SVG с высотой».
  Map<String, _Lifted> _matched = const {};
  List<MapBuilding>? _matchedFor;
  int _matchedSvg = -1;

  double _startScale = 1;
  Offset _startScene = Offset.zero;
  Offset _lastFocal = Offset.zero;
  Offset _doubleTapPos = Offset.zero;

  /// Выбранные категории. Пустой набор = показывать все.
  final Set<BuildingCategory> _filters = {};

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this);
    _selectedId = widget.focusBuildingId;
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get _scale => _controller.value.storage[0];

  /// Точка здания для маркера и фокуса: центр крыши (если здание найдено в SVG).
  Offset _anchor(MapBuilding b) => _matched[b.id]?.anchor ?? b.center;

  Matrix4 _clampMatrix(Matrix4 m) {
    if (_viewport == Size.zero) return m;
    final s = m.storage[0];
    final t = m.getTranslation();
    final c = kMapContent;
    final availH = _viewport.height - kTopInset;

    final double dx;
    if (c.width * s <= _viewport.width) {
      dx = (_viewport.width - c.width * s) / 2 - c.left * s;
    } else {
      dx = t.x.clamp(_viewport.width - c.right * s, -c.left * s).toDouble();
    }

    final double dy;
    if (c.height * s <= availH) {
      dy = kTopInset + (availH - c.height * s) / 2 - c.top * s;
    } else {
      dy = t.y
          .clamp(_viewport.height - c.bottom * s, kTopInset - c.top * s)
          .toDouble();
    }

    return Matrix4.translationValues(
      dx,
      dy,
      0,
    ).multiplied(Matrix4.diagonal3Values(s, s, 1.0));
  }

  Matrix4 _anchored(double scale, Offset scene, Offset screen) {
    final t = screen - scene * scale;
    return _clampMatrix(
      Matrix4.translationValues(
        t.dx,
        t.dy,
        0,
      ).multiplied(Matrix4.diagonal3Values(scale, scale, 1.0)),
    );
  }

  Matrix4 _fitMatrix() =>
      _clampMatrix(Matrix4.diagonal3Values(_fitScale, _fitScale, 1));

  Matrix4 _focusMatrix(Offset point, double scale) {
    final double visibleHeight = _viewport.height - kTopInset;
    final double targetY = kTopInset + visibleHeight * 0.25;

    return _anchored(scale, point, Offset(_viewport.width / 2, targetY));
  }

  void _animateTo(
    Matrix4 target, {
    Duration duration = const Duration(milliseconds: 380),
    Curve curve = Curves.easeOutCubic,
  }) {
    _anim.stop();
    final old = _animListener;
    if (old != null) _anim.removeListener(old);

    final tween = Matrix4Tween(begin: _controller.value, end: target);
    final curved = CurvedAnimation(parent: _anim, curve: curve);
    void listener() => _controller.value = tween.evaluate(curved);
    _animListener = listener;

    _anim.duration = duration;
    _anim.addListener(listener);
    _anim.forward(from: 0);
  }

  void _focusBuilding(MapBuilding b, {bool animate = true}) {
    final rect = _matched[b.id]?.roofBounds ?? b.rect;
    final visibleHeight = _viewport.height - kTopInset;

    final maxW = _viewport.width * 0.6;
    final maxH = visibleHeight * 0.35;

    final scaleX = maxW / (rect.width == 0 ? 1 : rect.width);
    final scaleY = maxH / (rect.height == 0 ? 1 : rect.height);

    final dynamicScale = math.min(scaleX, scaleY);
    final s = dynamicScale.clamp(1.8, 4.0).toDouble();

    final target = _focusMatrix(_anchor(b), s);
    if (animate) {
      _animateTo(target);
    } else {
      _controller.value = target;
    }
  }

  Future<void> _search(List<MapBuilding> all) async {
    final b = await showSearch<MapBuilding?>(
      context: context,
      delegate: BuildingSearchDelegate(all),
    );
    if (b == null || !mounted) return;
    if (_filters.isNotEmpty && !_filters.contains(b.category)) {
      setState(_filters.clear); // иначе маркер здания был бы скрыт
    }
    _onBuildingTap(b);
  }

  void _onScaleStart(ScaleStartDetails d) {
    _anim.stop();
    _startScale = _scale;
    _startScene = _controller.toScene(d.localFocalPoint);
    _lastFocal = d.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    _lastFocal = d.localFocalPoint;
    final s = (_startScale * d.scale)
        .clamp(_fitScale * 0.8, kMaxScale * 1.2)
        .toDouble();
    _controller.value = _anchored(s, _startScene, d.localFocalPoint);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    final s = _scale;
    final limited = s.clamp(_fitScale, kMaxScale).toDouble();

    if ((s - limited).abs() > 0.001) {
      final scene = _controller.toScene(_lastFocal);
      _animateTo(
        _anchored(limited, scene, _lastFocal),
        duration: const Duration(milliseconds: 260),
      );
      return;
    }

    final v = d.velocity.pixelsPerSecond;
    if (d.pointerCount == 0 && v.distance > 200) {
      final t = _controller.value.getTranslation();

      final target = _clampMatrix(
        Matrix4.translationValues(
          t.x + v.dx * 0.25,
          t.y + v.dy * 0.25,
          0,
        ).multiplied(Matrix4.diagonal3Values(s, s, 1.0)),
      );

      _animateTo(
        target,
        duration: const Duration(milliseconds: 550),
        curve: Curves.decelerate,
      );
    }
  }

  void _onDoubleTap() {
    final scene = _controller.toScene(_doubleTapPos);
    if (_scale > _fitScale * 1.3) {
      _animateTo(_fitMatrix());
    } else {
      final target = math.max(_fitScale * 3, 2.5).clamp(_fitScale, kMaxScale);
      _animateTo(_anchored(target.toDouble(), scene, _doubleTapPos));
    }
  }

  Path? _exactShape(MapBuilding b) {
    final poly = b.polygon;
    if (poly != null && poly.isNotEmpty) {
      return Path()..addPolygon(poly, true);
    }
    return _shapes[b.id];
  }

  /// Контур подсветки: крыша (если здание найдено в SVG), иначе прежняя логика.
  Path _highlightShape(MapBuilding b) =>
      _matched[b.id]?.roof ?? _exactShape(b) ?? (Path()..addRect(b.rect));

  MapBuilding? _hitTest(List<MapBuilding> buildings, Offset scenePoint) {
    MapBuilding? best;
    var bestDist = double.infinity;

    for (final b in buildings) {
      bool isHit;
      Offset center = b.center;

      final lifted = _matched[b.id];
      if (lifted != null) {
        isHit = lifted.hit.contains(scenePoint);
        center = lifted.anchor;
      } else {
        final exact = _exactShape(b);
        if (exact != null) {
          isHit = exact.contains(scenePoint);
        } else {
          final slop = kHitSlop / (_scale == 0 ? 1.0 : _scale);
          isHit = b.rect.inflate(slop).contains(scenePoint);
        }
      }

      if (isHit) {
        final d = (center - scenePoint).distanceSquared;
        if (d < bestDist) {
          bestDist = d;
          best = b;
        }
      }
    }
    return best;
  }

  void _handleTap(List<MapBuilding> buildings, Offset viewportPoint) {
    MapBuilding? bestMarker;
    var bestDist = 24.0;

    for (final b in buildings) {
      final markerScreenPos = MatrixUtils.transformPoint(
        _controller.value,
        _anchor(b),
      );
      final dist = (markerScreenPos - viewportPoint).distance;
      if (dist < bestDist) {
        bestDist = dist;
        bestMarker = b;
      }
    }

    if (bestMarker != null) {
      _onBuildingTap(bestMarker);
      return;
    }

    final hit = _hitTest(buildings, _controller.toScene(viewportPoint));
    if (hit != null) _onBuildingTap(hit);
  }

  void _onBuildingTap(MapBuilding b) {
    setState(() => _selectedId = b.id);
    _focusBuilding(b);

    // Режим выбора места: шторку не показываем, подтверждение — снизу.
    if (widget.selectionMode) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.2,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return BuildingSheet(
              building: b,
              controller: scrollController,
              onClose: () => Navigator.pop(context),
            );
          },
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _selectedId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final buildingsAsync = ref.watch(buildingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    _shapes = ref.watch(buildingShapesProvider).value ?? const {};
    final svgBuildings = ref.watch(svgBuildingsProvider).value ?? const [];

    final taskCounts = ref.watch(buildingTaskCountsProvider);
    final selected = _selectedId == null
        ? null
        : ref.watch(buildingByIdProvider(_selectedId!));

    final searchActions = [
      IconButton(
        tooltip: 'Поиск',
        icon: const Icon(Icons.search),
        onPressed: buildingsAsync.value == null
            ? null
            : () => _search(buildingsAsync.value!),
      ),
    ];

    return Scaffold(
      appBar: widget.selectionMode
          ? AppBar(title: const Text('Выберите место'), actions: searchActions)
          : plannerAppBar(context, 'Карта кампуса', actions: searchActions),
      bottomNavigationBar: widget.selectionMode
          ? _SelectBar(
              building: selected,
              onConfirm: () => context.pop(selected!.id),
            )
          : null,
      body: buildingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Не удалось загрузить карту: $e')),
        data: (all) {
          // Пересчитываем сопоставление только при смене данных.
          if (!identical(_matchedFor, all) ||
              _matchedSvg != svgBuildings.length) {
            _matchedFor = all;
            _matchedSvg = svgBuildings.length;
            _matched = _matchBuildings(all, svgBuildings);
          }

          final buildings = _filters.isEmpty
              ? all
              : [
                  for (final b in all)
                    if (_filters.contains(b.category)) b,
                ];

          return LayoutBuilder(
            builder: (context, constraints) {
              final currentSize = constraints.biggest;

              if (currentSize.width < 300 || currentSize.height < 300) {
                return const Center(child: CircularProgressIndicator());
              }

              if (_viewport != currentSize) {
                _viewport = currentSize;
                _fitScale = math.min(
                  _viewport.width / kMapContent.width,
                  (_viewport.height - kTopInset) / kMapContent.height,
                );

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (!_isInitialized) {
                    _isInitialized = true;
                    final id = widget.focusBuildingId;
                    final target = all.where((b) => b.id == id).firstOrNull;
                    if (target != null) {
                      _focusBuilding(target, animate: false);
                    } else {
                      _controller.value = _fitMatrix();
                    }
                  } else {
                    _controller.value = _scale < _fitScale
                        ? _fitMatrix()
                        : _clampMatrix(_controller.value);
                  }
                });
              }

              return Stack(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _onScaleStart,
                    onScaleUpdate: _onScaleUpdate,
                    onScaleEnd: _onScaleEnd,
                    onTapUp: (d) => _handleTap(buildings, d.localPosition),
                    onDoubleTapDown: (d) => _doubleTapPos = d.localPosition,
                    onDoubleTap: _onDoubleTap,
                    child: ClipRect(
                      child: SizedBox.expand(
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              top: 0,
                              width: kMapSize,
                              height: kMapSize,
                              child: ValueListenableBuilder<Matrix4>(
                                valueListenable: _controller,
                                builder: (context, matrix, child) => Transform(
                                  transform: matrix,
                                  alignment: Alignment.topLeft,
                                  child: child,
                                ),
                                child: SizedBox(
                                  width: kMapSize,
                                  height: kMapSize,
                                  child: Stack(
                                    children: [
                                      // Тяжёлый SVG выделен в отдельный слой:
                                      // не перерисовывается при движении карты
                                      // и подсветке здания.
                                      RepaintBoundary(
                                        child: ColoredBox(
                                          color: isDarkMode
                                              ? const Color(0xFF0B132B)
                                              : const Color(0xFFF8FAFC),
                                          child: SvgPicture.asset(
                                            isDarkMode
                                                ? 'assets/images/main_map_dark.svg'
                                                : 'assets/images/main_map_light.svg',
                                            width: kMapSize,
                                            height: kMapSize,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                      for (final b in buildings)
                                        if (b.id == _selectedId)
                                          Positioned.fill(
                                            child: IgnorePointer(
                                              child: CustomPaint(
                                                painter: _ShapeHighlightPainter(
                                                  path: _highlightShape(b),
                                                  sweep: _matched[b.id]?.hit,
                                                  fill: scheme.secondary
                                                      .withValues(alpha: 0.35),
                                                  stroke: scheme.secondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: ValueListenableBuilder<Matrix4>(
                      valueListenable: _controller,
                      builder: (context, matrix, _) {
                        final currentScale = matrix.storage[0];
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final b in buildings)
                              _buildMarkerOverlay(
                                context: context,
                                b: b,
                                matrix: matrix,
                                currentScale: currentScale,
                                isDarkMode: isDarkMode,
                                scheme: scheme,
                                taskCount: taskCounts[b.id] ?? 0,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _CategoryFilterBar(
                      selected: _filters,
                      onToggle: (c) => setState(() {
                        _filters.contains(c)
                            ? _filters.remove(c)
                            : _filters.add(c);
                      }),
                      onClear: () => setState(_filters.clear),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildMarkerOverlay({
    required BuildContext context,
    required MapBuilding b,
    required Matrix4 matrix,
    required double currentScale,
    required bool isDarkMode,
    required ColorScheme scheme,
    required int taskCount,
  }) {
    final screenPos = MatrixUtils.transformPoint(matrix, _anchor(b));

    if (screenPos.dx < -200 ||
        screenPos.dx > _viewport.width + 200 ||
        screenPos.dy < -200 ||
        screenPos.dy > _viewport.height + 200) {
      return const SizedBox.shrink();
    }

    final isSelected = b.id == _selectedId;
    final showLabel = currentScale >= kLabelsMinScale || isSelected;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: screenPos.dx - 22,
          top: screenPos.dy - 22,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: isSelected ? scheme.primary : scheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.primary, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(
                  categoryIcon(b.category),
                  size: 14,
                  color: isSelected ? scheme.onPrimary : scheme.primary,
                ),
              ),
            ),
          ),
        ),
        if (taskCount > 0)
          Positioned(
            left: screenPos.dx + 2,
            top: screenPos.dy - 18,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.secondary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.surface, width: 1.5),
              ),
              child: Text(
                taskCount > 99 ? '99+' : '$taskCount',
                style: TextStyle(
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSecondary,
                ),
              ),
            ),
          ),
        if (showLabel)
          Positioned(
            left: screenPos.dx - 65,
            top: screenPos.dy + 14,
            child: IgnorePointer(
              child: SizedBox(
                width: 130,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDarkMode
                          ? Colors.black.withValues(alpha: 0.65)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      b.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDarkMode ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.selected,
    required this.onToggle,
    required this.onClear,
  });

  final Set<BuildingCategory> selected;
  final ValueChanged<BuildingCategory> onToggle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          AppChoiceChip(
            label: 'Все',
            selected: selected.isEmpty,
            onSelected: (_) => onClear(),
          ),
          for (final c in BuildingCategory.values)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: AppChoiceChip(
                label: c.label,
                icon: categoryIcon(c),
                selected: selected.contains(c),
                onSelected: (_) => onToggle(c),
              ),
            ),
        ],
      ),
    );
  }
}

class _SelectBar extends StatelessWidget {
  const _SelectBar({required this.building, required this.onConfirm});
  final MapBuilding? building;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  building?.name ?? 'Нажмите на здание на карте',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              // minimumSize переопределён: в теме у FilledButton ширина
              // бесконечная, внутри Row это ломает layout.
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
                onPressed: building == null ? null : onConfirm,
                child: const Text('Выбрать'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Подсветка выбранного здания: тонированный объём (стены) и крыша.
class _ShapeHighlightPainter extends CustomPainter {
  _ShapeHighlightPainter({
    required this.path,
    required this.fill,
    required this.stroke,
    this.sweep,
  });

  final Path path;
  final Path? sweep;
  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final s = sweep;
    if (s != null) {
      canvas.drawPath(s, Paint()..color = fill.withValues(alpha: 0.16));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ShapeHighlightPainter old) =>
      old.fill != fill ||
      old.stroke != stroke ||
      old.path != path ||
      old.sweep != sweep;
}
