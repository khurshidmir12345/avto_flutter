/// Ilova qaysi backendga ulanishini belgilaydi.
///
/// `dev` branchda default — DEV server. Prod build uchun:
///   flutter build apk --release --dart-define=API_ENV=prod
class AppEnv {
  static const String name = String.fromEnvironment('API_ENV', defaultValue: 'dev');

  static bool get isProd => name == 'prod';
  static bool get isDev => !isProd;

  static const String host = name == 'prod' ? 'https://avtovodiy.uz' : 'https://dev.avtovodiy.uz';

  /// Yandex MapKit kaliti: --dart-define=YANDEX_MAPKIT_KEY=...
  /// (developer.tech.yandex.ru → MapKit Mobile SDK)
  static const String yandexMapkitKey = String.fromEnvironment(
    'YANDEX_MAPKIT_KEY',
    defaultValue: '68aee0b0-392a-4f7a-aaab-60ec9492c2db',
  );

  static bool get hasMapKey => yandexMapkitKey.isNotEmpty;
}
