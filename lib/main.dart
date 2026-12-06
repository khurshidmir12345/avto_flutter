import 'package:flutter/material.dart';
import 'package:yandex_maps_mapkit_lite/init.dart' as mapkit_init;
import 'app.dart';
import 'config/env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppEnv.hasMapKey) {
    try {
      await mapkit_init.initMapkit(apiKey: AppEnv.yandexMapkitKey, locale: 'uz_UZ');
    } catch (_) {
      // Xarita ishga tushmasa ham ilovaning qolgan qismi ishlayveradi
    }
  }
  runApp(const AvtoVodiyApp());
}
