import 'package:flutter/material.dart';
import 'package:yandex_maps_mapkit_lite/init.dart' as mapkit_init;
import 'app.dart';
import 'config/env.dart';

/// Xarita ishga tushmagan bo'lsa — sababi (xarita ekranida ko'rsatiladi).
String? mapkitInitError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppEnv.hasMapKey) {
    try {
      await mapkit_init.initMapkit(apiKey: AppEnv.yandexMapkitKey);
    } catch (e) {
      // Xarita ishlamasa ham ilovaning qolgan qismi ishlayveradi
      mapkitInitError = e.toString();
    }
  }
  runApp(const AvtoVodiyApp());
}
