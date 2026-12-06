import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:yandex_maps_mapkit_lite/image.dart' as yimg;
import 'package:yandex_maps_mapkit_lite/mapkit.dart' as ymk;
import 'package:yandex_maps_mapkit_lite/mapkit_factory.dart';

import '../../config/env.dart';
import '../../utils/constants.dart';

/// Farg'ona vodiysi markazi — xarita birinchi ochilganda.
const kValleyCenter = ymk.Point(latitude: 40.72, longitude: 71.75);
const kValleyZoom = 8.4;

ymk.CameraPosition cameraAt(ymk.Point target, double zoom) =>
    ymk.CameraPosition(target, zoom: zoom, azimuth: 0, tilt: 0);

const kSmoothMove = ymk.Animation(type: ymk.AnimationType.Smooth, duration: 0.45);

/// PNG baytlardan MapKit ikonkasi. [id] bir xil rasmni qayta yuklamaslik uchun.
yimg.ImageProvider mapIcon(Uint8List png, String id, double pixelRatio) {
  return yimg.ImageProvider.fromImageProvider(MemoryImage(png, scale: pixelRatio), id: id);
}

/// MapKit'ni ilova oldinga/orqaga o'tishiga qarab yoqadi/o'chiradi.
mixin MapkitLifecycle<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  void startMapkitLifecycle() {
    WidgetsBinding.instance.addObserver(this);
    mapkit.onStart();
  }

  void stopMapkitLifecycle() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      mapkit.onStart();
    } else if (state == AppLifecycleState.paused) {
      mapkit.onStop();
    }
  }
}

// MapKit listener'lari zaif havola bilan saqlanadi — ularni State maydonida ushlab turish shart.

class CameraListener implements ymk.MapCameraListener {
  CameraListener(this.onChanged);
  final void Function(ymk.CameraPosition position, bool finished) onChanged;

  @override
  void onCameraPositionChanged(
    ymk.Map map,
    ymk.CameraPosition cameraPosition,
    ymk.CameraUpdateReason cameraUpdateReason,
    bool finished,
  ) =>
      onChanged(cameraPosition, finished);
}

class ObjectTapListener implements ymk.MapObjectTapListener {
  ObjectTapListener(this.onTap);
  final bool Function(ymk.MapObject object) onTap;

  @override
  bool onMapObjectTap(ymk.MapObject mapObject, ymk.Point point) => onTap(mapObject);
}

class ClusterAddedListener implements ymk.ClusterListener {
  ClusterAddedListener(this.onAdded);
  final void Function(ymk.Cluster cluster) onAdded;

  @override
  void onClusterAdded(ymk.Cluster cluster) => onAdded(cluster);
}

class ClusterTap implements ymk.ClusterTapListener {
  ClusterTap(this.onTap);
  final bool Function(ymk.Cluster cluster) onTap;

  @override
  bool onClusterTap(ymk.Cluster cluster) => onTap(cluster);
}

class MapInputHandler implements ymk.MapInputListener {
  MapInputHandler({this.onTap});
  final void Function(ymk.Point point)? onTap;

  @override
  void onMapTap(ymk.Map map, ymk.Point point) => onTap?.call(point);

  @override
  void onMapLongTap(ymk.Map map, ymk.Point point) {}
}

/// Foydalanuvchi joyini olish (ruxsat so'rab). Xatolikda sabab matni qaytadi.
Future<({ymk.Point? point, String? error})> getMyLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return (point: null, error: 'Telefonda joylashuv (GPS) o\'chirilgan');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      return (point: null, error: 'Joylashuvga ruxsat berilmadi');
    }
    final last = await Geolocator.getLastKnownPosition();
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
    ).catchError((_) => last ?? (throw Exception('no position')));
    return (point: ymk.Point(latitude: pos.latitude, longitude: pos.longitude), error: null);
  } catch (_) {
    return (point: null, error: 'Joylashuvni aniqlab bo\'lmadi');
  }
}

/// Yandex kaliti berilmagan build uchun tushunarli xabar.
class MapUnavailable extends StatelessWidget {
  const MapUnavailable({super.key, this.details});

  /// Texnik sabab (xatolikni aniqlash uchun)
  final String? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PhosphorIcon(PhosphorIconsDuotone.mapTrifold, size: 72, color: AppColors.primary),
            const SizedBox(height: 16),
            Text('Xarita vaqtincha mavjud emas',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              AppEnv.hasMapKey
                  ? 'Xaritani yuklab bo\'lmadi. Keyinroq qayta urinib ko\'ring.'
                  : 'Ilovaning bu versiyasida xarita kaliti sozlanmagan.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (details != null) ...[
              const SizedBox(height: 12),
              SelectableText(
                details!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Doiraviy tugma (xarita ustida).
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({super.key, required this.icon, required this.onTap, this.loading = false, this.tooltip});

  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: theme.colorScheme.surface,
        shape: const CircleBorder(),
        elevation: 4,
        shadowColor: Colors.black38,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: loading ? null : onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                    )
                  : PhosphorIcon(icon, size: 22, color: AppColors.primary),
            ),
          ),
        ),
      ),
    );
  }
}
