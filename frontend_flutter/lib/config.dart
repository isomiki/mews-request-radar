// Backend base URL. Set at run/build time:
//   fvm flutter run --dart-define=API_BASE_URL=http://192.168.x.y:3000
//
// If unset, the default below points at localhost which only works when the
// Android device is connected via USB and `adb reverse tcp:3000 tcp:3000` is
// running. The app's banner will surface a connectivity error otherwise.
class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );

  // 10 demo rooms (mirrors backend/src/seeds.ts).
  static const List<String> demoRooms = [
    '101',
    '117',
    '205',
    '218',
    '305',
    '412',
    '510',
    '612',
    '707',
    '815',
  ];
}
