import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../radio/radio_station.dart';
import '../radio/song_recognizer.dart';
import 'google_token_provider.dart';

/// Legătura cu Ethnic House (jocul): același cont Google = același jucător.
/// Melodiile recunoscute (Shazam) și posturile favorite merg în ambele sensuri:
/// ce găsești în MusicSync apare la radioul din casele jocului și invers.
/// Totul se face în tăcere; fără cont Google conectat nu se trimite nimic.
class EthnicSync {
  EthnicSync._();

  static const String baseUrl = 'https://ethnic-house-production.up.railway.app';
  static final GoogleTokenProvider _tokens = GoogleTokenProvider();
  static const String _kLastPull = 'ethnic_sync_last_pull';

  static Future<Map<String, String>?> _headers() async {
    final token = await _tokens.accessToken();
    if (token == null || token.isEmpty) return null;
    return {'Authorization': 'Bearer $token', 'Content-Type': 'application/json', 'Accept': 'application/json'};
  }

  static Future<http.Response?> _call(String method, String path, [Object? body]) async {
    var headers = await _headers();
    if (headers == null) return null;
    Future<http.Response> send(Map<String, String> h) {
      final uri = Uri.parse('$baseUrl$path');
      final b = body == null ? null : jsonEncode(body);
      switch (method) {
        case 'POST':
          return http.post(uri, headers: h, body: b).timeout(const Duration(seconds: 15));
        case 'DELETE':
          return http.delete(uri, headers: h).timeout(const Duration(seconds: 15));
        default:
          return http.get(uri, headers: h).timeout(const Duration(seconds: 15));
      }
    }

    try {
      var res = await send(headers);
      if (res.statusCode == 401) {
        // tokenul a expirat: unul nou, în tăcere
        final fresh = await _tokens.refreshAccessToken();
        if (fresh == null) return null;
        headers = {...headers, 'Authorization': 'Bearer $fresh'};
        res = await send(headers);
      }
      return res;
    } catch (e) {
      debugPrint('[EthnicSync] $method $path: $e');
      return null;
    }
  }

  // ── Melodiile găsite ─────────────────────────────────────────────────────

  /// Trimite în cont o melodie găsită aici (apare și la radioul din joc).
  static Future<void> pushSong(RecognizedSong s) async {
    if (s.title.trim().isEmpty) return;
    await _call('POST', '/api/music/songs', {
      'title': s.title,
      'artist': s.artist,
      'album': s.album,
      'released': s.releaseDate,
      'url': s.songLink.startsWith('https://') ? s.songLink : '',
      'station': s.stationName ?? '',
      'source': 'MusicSync',
      'at': s.recognizedAt.toUtc().toIso8601String(),
    });
  }

  /// Aduce melodiile găsite în joc (și pe alte dispozitive) în istoricul de aici; întoarce istoricul nou
  /// (sau null dacă nu s-a putut / nu e nimic nou).
  static Future<List<RecognizedSong>?> syncHistory() async {
    final res = await _call('GET', '/api/music/songs');
    if (res == null || res.statusCode != 200) return null;
    final List<dynamic> remote;
    try {
      remote = (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['songs'] as List<dynamic>? ?? [];
    } catch (_) {
      return null;
    }
    final local = await SongRecognizer.loadHistory();
    final key = (String t, String a) => '${t.toLowerCase()}|${a.toLowerCase()}';
    final have = {for (final s in local) key(s.title, s.artist)};
    final added = <RecognizedSong>[];
    for (final r in remote) {
      if (r is! Map) continue;
      final title = '${r['title'] ?? ''}';
      final artist = '${r['artist'] ?? ''}';
      if (title.isEmpty || have.contains(key(title, artist))) continue;
      have.add(key(title, artist));
      final station = '${r['station'] ?? ''}';
      added.add(RecognizedSong(
        title: title,
        artist: artist,
        album: '${r['album'] ?? ''}',
        releaseDate: '${r['released'] ?? ''}',
        songLink: '${r['url'] ?? ''}',
        recognizedAt: DateTime.tryParse('${r['at'] ?? ''}')?.toLocal() ?? DateTime.now(),
        stationName: station.isEmpty ? (r['source'] == 'Ethnic House' ? 'Ethnic House' : null) : station,
      ));
    }
    // ce s-a găsit doar aici (înainte de legătură) urcă și el în cont
    final remoteKeys = {for (final r in remote) if (r is Map) key('${r['title'] ?? ''}', '${r['artist'] ?? ''}')};
    for (final s in local.take(50)) {
      if (!remoteKeys.contains(key(s.title, s.artist))) unawaited(pushSong(s));
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastPull, DateTime.now().toIso8601String());
    if (added.isEmpty) return null;
    final merged = [...local, ...added]..sort((a, b) => b.recognizedAt.compareTo(a.recognizedAt));
    await SongRecognizer.saveHistory(merged);
    return merged;
  }

  // ── Posturile favorite ───────────────────────────────────────────────────

  static String _gameId(RadioStation s) {
    final u = s.uuid;
    if (u.startsWith('rb-') || u.startsWith('b-')) return u;
    return RegExp(r'^[0-9a-f]{8}-').hasMatch(u) ? 'rb-$u' : 'b-$u';
  }

  static Future<void> pushFavorite(RadioStation s, bool added) async {
    if (added) {
      await _call('POST', '/api/music/favorites', {
        'station': {'id': _gameId(s), 'name': s.name, 'url': s.streamUrl, 'logo': s.favicon, 'country': s.country},
      });
    } else {
      await _call('DELETE', '/api/music/favorites/${Uri.encodeComponent(_gameId(s))}');
    }
  }

  /// Posturile puse la favorite în joc (sau pe alt dispozitiv) care lipsesc aici.
  // ?? Costume tradi?ionale (doar citire GET ? editarea se face din Portal / Ethnic House) ??

  /// Cite?te costumele tradi?ionale selectate pentru fiecare ?ar? din Unified
  /// Portal / Ethnic House (GET /api/hub/costumes). Folose?te contul Google
  /// conectat c?nd exist?, altfel cite?te costumele implicite. MusicSync nu
  /// trimite niciodat? POST pentru modificarea costumelor.
  static Future<Map<String, dynamic>?> fetchCostumeThemes() async {
    http.Response? res = await _call('GET', '/api/hub/costumes');
    if (res == null) {
      // Conectat, dar serverul sau Google nu raspund: raman costumele stiute,
      // nu cele implicite
      if ((await SharedPreferences.getInstance()).getString('user_logged_email') != null) return null;
      // Neconectat la Google -> citire public? (GET) a costumelor implicite
      try {
        res = await http
            .get(Uri.parse('$baseUrl/api/hub/costumes'), headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('[EthnicSync] GET /api/hub/costumes (anon): $e');
        return null;
      }
    }
    if (res.statusCode != 200) return null;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<RadioStation>> remoteFavorites() async {
    final res = await _call('GET', '/api/music/favorites');
    if (res == null || res.statusCode != 200) return const [];
    try {
      final list = (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['stations'] as List<dynamic>? ?? [];
      return [
        for (final r in list)
          if (r is Map && '${r['url'] ?? ''}'.startsWith('http'))
            RadioStation(
              uuid: '${r['id'] ?? r['url']}'.replaceFirst(RegExp(r'^rb-'), ''),
              name: '${r['name'] ?? 'Radio'}',
              streamUrl: '${r['url']}',
              favicon: '${r['logo'] ?? ''}',
              country: '${r['country'] ?? ''}',
              isHls: '${r['url']}'.contains('.m3u8'),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }
}
