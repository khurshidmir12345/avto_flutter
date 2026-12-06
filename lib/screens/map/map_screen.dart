import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:yandex_maps_mapkit_lite/mapkit.dart' as ymk;
import 'package:yandex_maps_mapkit_lite/yandex_map.dart';

import '../../config/env.dart';
import '../../main.dart' show mapkitInitError;
import '../../models/map_pin_model.dart';
import '../../services/elonlar_service.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/map/car_marker_painter.dart';
import '../../widgets/map/yandex_map_support.dart';
import '../listings/elon_detail_screen.dart';

/// Xarita: e'lonlar mashinani ko'rish joyida, narxi va mashina rangidagi stiker bilan.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver, MapkitLifecycle {
  final _service = ElonlarService();
  final _searchController = TextEditingController();

  ymk.MapWindow? _mapWindow;
  ymk.ClusterizedPlacemarkCollection? _collection;
  ymk.PlacemarkMapObject? _myLocationMark;

  /// e'lon id → xaritadagi belgi
  final Map<int, ymk.PlacemarkMapObject> _placemarks = {};
  final Map<int, MapPinModel> _pins = {};

  MapPinModel? _selected;
  bool _loading = false;
  bool _locating = false;
  bool _truncated = false;
  bool _zoomedOut = false;
  String? _error;
  Timer? _debounce;
  int _requestSeq = 0;

  late final _cameraListener = CameraListener(_onCamera);
  late final _tapListener = ObjectTapListener(_onPlacemarkTap);
  late final _clusterListener = ClusterAddedListener(_onClusterAdded);
  late final _clusterTap = ClusterTap(_onClusterTap);
  late final _inputListener = MapInputHandler(onTap: (_) => _select(null));

  double get _ratio => MediaQuery.of(context).devicePixelRatio;

  @override
  void initState() {
    super.initState();
    if (AppEnv.hasMapKey) startMapkitLifecycle();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    if (AppEnv.hasMapKey) stopMapkitLifecycle();
    super.dispose();
  }

  // ------------------------------------------------------------------ xarita

  void _onMapCreated(ymk.MapWindow window) {
    _mapWindow = window;
    final map = window.map;
    map.nightModeEnabled = Theme.of(context).brightness == Brightness.dark;
    map.move(cameraAt(kValleyCenter, kValleyZoom));
    map.addCameraListener(_cameraListener);
    map.addInputListener(_inputListener);

    _collection = map.mapObjects.addClusterizedPlacemarkCollection(_clusterListener);
    _collection!.addTapListener(_tapListener);

    // Kamera vodiyga joylashib, xarita o'lchami aniq bo'lgach yuklaymiz
    _debounce = Timer(const Duration(milliseconds: 700), _loadVisible);
  }

  void _onCamera(ymk.CameraPosition position, bool finished) {
    if (finished) _scheduleLoad();
  }

  void _scheduleLoad({bool immediate = false}) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: immediate ? 0 : 350), _loadVisible);
  }

  Future<void> _loadVisible() async {
    final window = _mapWindow;
    if (window == null || !mounted) return;

    // Juda uzoqlashtirilgan (butun mamlakat/dunyo) — so'rov yubormaymiz
    if (window.map.cameraPosition.zoom < 6) {
      setState(() {
        _error = null;
        _zoomedOut = true;
      });
      return;
    }
    if (_zoomedOut) setState(() => _zoomedOut = false);

    final region = window.map.visibleRegion;
    final lats = [region.topLeft.latitude, region.topRight.latitude, region.bottomLeft.latitude, region.bottomRight.latitude];
    final lngs = [region.topLeft.longitude, region.topRight.longitude, region.bottomLeft.longitude, region.bottomRight.longitude];
    var minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
    var minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);
    // Chetlarda ham pin tayyor tursin — 25% zaxira
    final padLat = (maxLat - minLat) * 0.25, padLng = (maxLng - minLng) * 0.25;
    minLat = math.max(-85, minLat - padLat);
    maxLat = math.min(85, maxLat + padLat);
    minLng = math.max(-180, minLng - padLng);
    maxLng = math.min(180, maxLng + padLng);

    final seq = ++_requestSeq;
    setState(() => _loading = true);
    final result = await _service.getMapPins(
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
      search: _searchController.text.trim(),
    );
    if (!mounted || seq != _requestSeq) return; // eskirgan javob

    setState(() {
      _loading = false;
      _error = result.error;
      _truncated = result.truncated;
    });
    if (result.error == null) await _syncPins(result.items);
  }

  Future<void> _syncPins(List<MapPinModel> items) async {
    final collection = _collection;
    if (collection == null) return;

    final incoming = {for (final p in items) p.id: p};

    // Ko'rinmay qolganlarini olib tashlash (tanlangani qoladi)
    for (final id in _placemarks.keys.toList()) {
      if (!incoming.containsKey(id) && id != _selected?.id) {
        collection.remove(_placemarks.remove(id)!);
        _pins.remove(id);
      }
    }

    for (final pin in items) {
      final existing = _placemarks[pin.id];
      final old = _pins[pin.id];
      _pins[pin.id] = pin;
      if (existing != null && old != null && old.narx == pin.narx && old.lat == pin.lat && old.lng == pin.lng) {
        continue;
      }
      final mark = existing ?? collection.addPlacemark();
      mark.geometry = ymk.Point(latitude: pin.lat, longitude: pin.lng);
      mark.userData = pin.id;
      await _applyIcon(mark, pin, selected: pin.id == _selected?.id);
      _placemarks[pin.id] = mark;
    }

    if (!mounted) return;
    collection.clusterPlacemarks(clusterRadius: 48, minZoom: 15);
    setState(() {});
  }

  Future<void> _applyIcon(ymk.PlacemarkMapObject mark, MapPinModel pin, {required bool selected}) async {
    final ratio = _ratio;
    final png = await CarMarkerPainter.carPin(
      price: pin.priceShort,
      carColor: carColorFromName(pin.rang),
      accent: AppColors.primary,
      pixelRatio: ratio,
      selected: selected,
      approx: pin.approx,
    );
    if (!mark.isValid()) return;
    mark.setIconWithStyle(
      mapIcon(png, 'car-${pin.priceShort}-${pin.rang}-$selected-${pin.approx}', ratio),
      ymk.IconStyle(
        anchor: const math.Point(0.5, 0.97),
        zIndex: selected ? 100 : (pin.approx ? 1 : 10),
        opacity: pin.approx && !selected ? 0.82 : 1,
      ),
    );
  }

  void _onClusterAdded(ymk.Cluster cluster) async {
    cluster.addClusterTapListener(_clusterTap);
    final ratio = _ratio;
    final png = await CarMarkerPainter.clusterPin(count: cluster.size, accent: AppColors.primary, pixelRatio: ratio);
    if (!cluster.isValid()) return;
    cluster.appearance.setIcon(mapIcon(png, 'cluster-${cluster.size}', ratio));
  }

  bool _onClusterTap(ymk.Cluster cluster) {
    final map = _mapWindow?.map;
    if (map == null) return true;
    final zoom = map.cameraPosition.zoom;
    map.move(cameraAt(cluster.appearance.geometry, math.min(zoom + 2.5, 17)), animation: kSmoothMove);
    return true;
  }

  bool _onPlacemarkTap(ymk.MapObject object) {
    final id = object.userData;
    if (id is int && _pins[id] != null) _select(_pins[id]);
    return true;
  }

  Future<void> _select(MapPinModel? pin) async {
    final prev = _selected;
    if (prev?.id == pin?.id) return;
    setState(() => _selected = pin);

    if (prev != null && _placemarks[prev.id] != null) {
      await _applyIcon(_placemarks[prev.id]!, prev, selected: false);
    }
    if (pin != null && _placemarks[pin.id] != null) {
      await _applyIcon(_placemarks[pin.id]!, pin, selected: true);
    }
  }

  Future<void> _goToMyLocation() async {
    setState(() => _locating = true);
    final result = await getMyLocation();
    if (!mounted) return;
    setState(() => _locating = false);

    final point = result.point;
    final map = _mapWindow?.map;
    if (point == null || map == null) {
      if (result.error != null) showSnackBar(context, result.error!, isError: true);
      return;
    }

    final ratio = _ratio;
    _myLocationMark ??= map.mapObjects.addPlacemark();
    _myLocationMark!.geometry = point;
    _myLocationMark!.setIconWithStyle(
      mapIcon(await _myLocationPng(ratio), 'my-location', ratio),
      const ymk.IconStyle(anchor: math.Point(0.5, 0.5), zIndex: 200),
    );
    map.move(cameraAt(point, 13), animation: kSmoothMove);
  }

  Future<Uint8List> _myLocationPng(double ratio) => CarMarkerPainter.myLocationDot(pixelRatio: ratio);

  void _openSelected() {
    final pin = _selected;
    if (pin == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ElonDetailScreen(elonId: pin.id)));
  }

  // --------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    if (!AppEnv.hasMapKey) return const MapUnavailable();
    if (mapkitInitError != null) return MapUnavailable(details: mapkitInitError);

    final bottomInset = _selected != null ? 150.0 : 16.0;

    return Stack(
      children: [
        Positioned.fill(child: YandexMap(onMapCreated: _onMapCreated)),
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: _buildSearchBar(),
        ),
        Positioned(
          top: 70,
          left: 0,
          right: 0,
          child: Center(child: _buildStatusChip()),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          right: 12,
          bottom: bottomInset,
          child: MapRoundButton(
            icon: PhosphorIconsRegular.navigationArrow,
            loading: _locating,
            tooltip: 'Mening joyim',
            onTap: _goToMyLocation,
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => SlideTransition(
              position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(anim),
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: _selected == null ? const SizedBox.shrink() : _buildPinCard(_selected!),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    final theme = Theme.of(context);
    return Material(
      elevation: 4,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      color: theme.colorScheme.surface,
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _scheduleLoad(immediate: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Marka yoki model: Cobalt, Malibu...',
          prefixIcon: PhosphorIcon(PhosphorIconsRegular.magnifyingGlass, color: theme.colorScheme.onSurfaceVariant),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchController.clear();
                    _scheduleLoad(immediate: true);
                  },
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    final theme = Theme.of(context);
    String text;
    if (_zoomedOut) {
      text = "E'lonlarni ko'rish uchun xaritani yaqinlashtiring";
    } else if (_error != null) {
      text = _error!;
    } else if (_loading && _pins.isEmpty) {
      text = 'Yuklanmoqda...';
    } else if (_pins.isEmpty) {
      text = 'Bu hududda e\'lon yo\'q';
    } else {
      text = '${_pins.length}${_truncated ? '+' : ''} ta e\'lon';
    }

    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_loading)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.primary),
                ),
              ),
            Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _error != null ? AppColors.error : theme.colorScheme.onSurface,
              ),
            ),
            if (_error != null)
              GestureDetector(
                onTap: () => _scheduleLoad(immediate: true),
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: PhosphorIcon(PhosphorIconsRegular.arrowClockwise, size: 16, color: AppColors.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinCard(MapPinModel pin) {
    final theme = Theme.of(context);
    final details = [
      if (pin.yil > 0) '${pin.yil}',
      if (pin.probeg > 0) '${formatBalanceAmount(pin.probeg)} km',
      if (pin.shahar != null && pin.shahar!.isNotEmpty) pin.shahar!,
    ].join(' · ');

    return Material(
      key: ValueKey(pin.id),
      elevation: 8,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(20),
      color: theme.colorScheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _openSelected,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: pin.thumb == null
                      ? ColoredBox(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          child: PhosphorIcon(PhosphorIconsDuotone.car, size: 40, color: AppColors.primary),
                        )
                      : CachedNetworkImage(
                          imageUrl: pin.thumb!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              PhosphorIcon(PhosphorIconsDuotone.car, size: 40, color: AppColors.primary),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pin.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pin.priceFull,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    if (pin.approx) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          PhosphorIcon(PhosphorIconsRegular.info, size: 13, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            'Taxminiy joy (shahar markazi)',
                            style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              PhosphorIcon(PhosphorIconsRegular.caretRight, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
