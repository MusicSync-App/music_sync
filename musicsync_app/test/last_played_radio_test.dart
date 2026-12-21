import 'package:flutter_test/flutter_test.dart';
import 'package:musicsync_app/radio/radio_repository.dart';
import 'package:musicsync_app/radio/radio_station.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LastPlayedRadio persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('round-trips JSON with station, map coordinates, zoom, and timestamp', () {
      const station = RadioStation(
        uuid: 'st-sarajevo-1',
        name: 'Radio Sarajevo',
        streamUrl: 'https://stream.example.org/sarajevo',
        countryCode: 'BA',
        country: 'Bosnia and Herzegovina',
        state: 'Sarajevo',
        lat: 43.8563,
        lon: 18.4131,
      );
      final playedAt = DateTime.utc(2026, 12, 21, 10, 30, 0);
      final original = LastPlayedRadio(
        station: station,
        lat: 43.8563,
        lon: 18.4131,
        zoom: 12.5,
        playedAt: playedAt,
      );

      final decoded = LastPlayedRadio.fromJson(original.toJson());
      expect(decoded.station.uuid, 'st-sarajevo-1');
      expect(decoded.station.name, 'Radio Sarajevo');
      expect(decoded.station.streamUrl, 'https://stream.example.org/sarajevo');
      expect(decoded.hasLocation, isTrue);
      expect(decoded.lat, closeTo(43.8563, 1e-6));
      expect(decoded.lon, closeTo(18.4131, 1e-6));
      expect(decoded.zoom, closeTo(12.5, 1e-6));
      expect(decoded.playedAt, playedAt);
    });

    test('locatedStation attaches saved map coordinates when station lacked them', () {
      const unlocated = RadioStation(
        uuid: 'st-athens-1',
        name: 'Athens Folk FM',
        streamUrl: 'https://stream.example.org/athens',
        countryCode: 'GR',
      );
      final saved = LastPlayedRadio(
        station: unlocated,
        lat: 37.9838,
        lon: 23.7275,
        zoom: 11.0,
      );

      expect(unlocated.hasLocation, isFalse);
      final placed = saved.locatedStation;
      expect(placed.hasLocation, isTrue);
      expect(placed.lat, closeTo(37.9838, 1e-6));
      expect(placed.lon, closeTo(23.7275, 1e-6));
    });

    test('clamps invalid zoom values when deserializing', () {
      final decodedLow = LastPlayedRadio.fromJson({
        'station': const RadioStation(
          uuid: 's1',
          name: 'Test',
          streamUrl: 'https://example.org/s1',
        ).toJson(),
        'lat': 44.4,
        'lon': 26.1,
        'zoom': 1.0,
      });
      final decodedHigh = LastPlayedRadio.fromJson({
        'station': const RadioStation(
          uuid: 's2',
          name: 'Test 2',
          streamUrl: 'https://example.org/s2',
        ).toJson(),
        'lat': 44.4,
        'lon': 26.1,
        'zoom': 24.0,
      });
      expect(decodedLow.zoom, 4.0);
      expect(decodedHigh.zoom, 16.0);
    });

    test('RadioRepository saves and reloads LastPlayedRadio across instances', () async {
      final repo1 = RadioRepository(useRadioGarden: false);
      expect(await repo1.loadLastPlayedRadio(), isNull);

      const station = RadioStation(
        uuid: 'st-bucharest-99',
        name: 'Radio Romania Actualitati',
        streamUrl: 'https://stream.example.org/rra',
        countryCode: 'RO',
        country: 'Romania',
        state: 'Bucharest',
        lat: 44.4268,
        lon: 26.1025,
      );
      await repo1.saveLastPlayedRadio(
        LastPlayedRadio(
          station: station,
          lat: 44.4268,
          lon: 26.1025,
          zoom: 11.5,
          playedAt: DateTime.utc(2026, 12, 21, 11, 0, 0),
        ),
      );

      final repo2 = RadioRepository(useRadioGarden: false);
      final loaded = await repo2.loadLastPlayedRadio();
      expect(loaded, isNotNull);
      expect(loaded!.station.uuid, 'st-bucharest-99');
      expect(loaded.station.name, 'Radio Romania Actualitati');
      expect(loaded.lat, closeTo(44.4268, 1e-6));
      expect(loaded.lon, closeTo(26.1025, 1e-6));
      expect(loaded.zoom, closeTo(11.5, 1e-6));
    });
  });
}
