// Runs the app and starts a test radio, to look at the notification on an emulator:
//   python tools/notification_demo/icy_server.py
//   flutter build apk --debug -t tools/notification_demo/main.dart --dart-define=CC=RO
import 'package:musicsync_app/main.dart' as app;
import 'package:musicsync_app/radio/radio_station.dart';

void main() {
  app.main();
  Future.delayed(const Duration(seconds: 12), () {
    app.GlobalAudioState.instance.playRadio(const RadioStation(
      uuid: 'demo',
      name: 'Radio România Folclor',
      streamUrl: 'http://10.0.2.2:8123/stream',
      favicon: '',
      country: 'România',
      countryCode: String.fromEnvironment('CC', defaultValue: 'RO'),
    ));
  });
}
