import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:yandex_maps_mapkit_lite/mapkit.dart' as ymk;
import 'package:yandex_maps_mapkit_lite/yandex_map.dart';

import '../../config/env.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/map/yandex_map_support.dart';

/// Tanlangan joy natijasi.
class PickedLocation {
  const PickedLocation({required this.lat, required this.lng, this.address});

  final double lat;
  final double lng;
  final String? address;
}

/// "Mashinani qayerda ko'rish mumkin?" — xaritani surib, markazdagi pin bilan joy tanlash.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, this.initial});

  final PickedLocation? initial;

  static Future<PickedLocation?> open(BuildContext context, {PickedLocation? initial}) {
    return Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(builder: (_) => LocationPickerScreen(initial: initial)),
    );
  }

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen>
    with WidgetsBindingObserver, MapkitLifecycle {
  late final _addressController = TextEditingController(text: widget.initial?.address ?? '');
  ymk.MapWindow? _mapWindow;
  ymk.Point? _center;
  bool _moving = false;
  bool _locating = false;

  late final _cameraListener = CameraListener((position, finished) {
    if (!mounted) return;
    setState(() {
      _center = position.target;
      _moving = !finished;
    });
  });

  @override
  void initState() {
    super.initState();
    if (AppEnv.hasMapKey) startMapkitLifecycle();
  }

  @override
  void dispose() {
    _addressController.dispose();
    if (AppEnv.hasMapKey) stopMapkitLifecycle();
    super.dispose();
  }

  void _onMapCreated(ymk.MapWindow window) {
    _mapWindow = window;
    final map = window.map;
    map.nightModeEnabled = Theme.of(context).brightness == Brightness.dark;
    map.addCameraListener(_cameraListener);

    final initial = widget.initial;
    if (initial != null) {
      final p = ymk.Point(latitude: initial.lat, longitude: initial.lng);
      map.move(cameraAt(p, 16));
      _center = p;
    } else {
      map.move(cameraAt(kValleyCenter, kValleyZoom));
      _center = kValleyCenter;
      _goToMyLocation(silent: true);
    }
  }

  Future<void> _goToMyLocation({bool silent = false}) async {
    setState(() => _locating = true);
    final result = await getMyLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (result.point == null) {
      if (!silent && result.error != null) showSnackBar(context, result.error!, isError: true);
      return;
    }
    _mapWindow?.map.move(cameraAt(result.point!, 16.5), animation: kSmoothMove);
  }

  void _confirm() {
    final c = _center;
    if (c == null) return;
    final zoom = _mapWindow?.map.cameraPosition.zoom ?? 0;
    if (zoom < 13) {
      showSnackBar(context, 'Aniqroq belgilash uchun xaritani yaqinlashtiring', isError: true);
      _mapWindow?.map.move(cameraAt(c, 15), animation: kSmoothMove);
      return;
    }
    final address = _addressController.text.trim();
    Navigator.pop(
      context,
      PickedLocation(lat: c.latitude, lng: c.longitude, address: address.isEmpty ? null : address),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Mashina qayerda?')),
      body: !AppEnv.hasMapKey
          ? const MapUnavailable()
          : Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: YandexMap(onMapCreated: _onMapCreated)),
                      // Markazdagi pin: xarita suriladi, pin joyida turadi
                      IgnorePointer(
                        child: Center(
                          child: AnimatedSlide(
                            duration: const Duration(milliseconds: 150),
                            offset: Offset(0, _moving ? -0.62 : -0.5),
                            child: _CenterPin(lifted: _moving),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 8,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: Material(
                          elevation: 3,
                          borderRadius: BorderRadius.circular(14),
                          color: theme.colorScheme.surface,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                PhosphorIcon(PhosphorIconsRegular.handPointing, color: AppColors.primary),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Xaritani suring va pinni mashinani ko\'rish mumkin bo\'lgan joyga qo\'ying',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 16,
                        child: MapRoundButton(
                          icon: PhosphorIconsRegular.navigationArrow,
                          loading: _locating,
                          tooltip: 'Mening joyim',
                          onTap: _goToMyLocation,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildBottomPanel(theme),
              ],
            ),
    );
  }

  Widget _buildBottomPanel(ThemeData theme) {
    return Material(
      elevation: 12,
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _addressController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Mo\'ljal (ixtiyoriy)',
                  hintText: 'Masalan: Qo\'qon avtobozori, 3-qator',
                  counterText: '',
                  prefixIcon: PhosphorIcon(PhosphorIconsRegular.signpost),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _moving ? null : _confirm,
                  icon: PhosphorIcon(PhosphorIconsBold.check, color: Colors.white),
                  label: const Text('Mashina shu yerda', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterPin extends StatelessWidget {
  const _CenterPin({required this.lifted});

  final bool lifted;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: lifted ? 0.35 : 0.25),
                blurRadius: lifted ? 14 : 8,
                offset: Offset(0, lifted ? 8 : 3),
              ),
            ],
          ),
          child: Center(child: PhosphorIcon(PhosphorIconsFill.car, color: Colors.white, size: 26)),
        ),
        Container(width: 3, height: 16, color: AppColors.primary),
      ],
    );
  }
}
