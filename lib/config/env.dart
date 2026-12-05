/// Ilova qaysi backendga ulanishini belgilaydi.
///
/// `dev` branchda default — DEV server. Prod build uchun:
///   flutter build apk --release --dart-define=API_ENV=prod
class AppEnv {
  static const String name = String.fromEnvironment('API_ENV', defaultValue: 'dev');

  static bool get isProd => name == 'prod';
  static bool get isDev => !isProd;

  static const String host = name == 'prod' ? 'https://avtovodiy.uz' : 'https://dev.avtovodiy.uz';
}
