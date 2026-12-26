import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/services/radio_stream.dart';
import 'package:amplayer/services/window_title.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/format.dart';
import 'package:amplayer/utils/history_store.dart';
import 'package:amplayer/utils/icy.dart';
import 'package:amplayer/utils/playlist_io.dart';
import 'package:amplayer/utils/stream_url.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

/// Builds a wire-format ICY stream with metadata interleaved every [metaInt]
/// audio bytes. `titles` are emitted in order; missing entries emit an empty
/// metadata block.
Uint8List _icyWire(
  List<int> audio, {
  required int metaInt,
  List<String?> titles = const [],
}) {
  final out = BytesBuilder();
  var metaIndex = 0;
  for (var i = 0; i < audio.length; i += metaInt) {
    final end = i + metaInt < audio.length ? i + metaInt : audio.length;
    out.add(audio.sublist(i, end));
    if (end - i < metaInt) break;
    final title = metaIndex < titles.length ? titles[metaIndex] : null;
    metaIndex++;
    if (title == null) {
      out.addByte(0);
    } else {
      final encoded = utf8.encode("StreamTitle='$title';");
      final blocks = (encoded.length + 15) ~/ 16;
      final padded = Uint8List(blocks * 16)..setAll(0, encoded);
      out.addByte(blocks);
      out.add(padded);
    }
  }
  return out.takeBytes();
}

void main() {
  group('validateStreamUrl', () {
    test('accepts http and https URLs and trims whitespace', () {
      final httpResult = validateStreamUrl('  http://example.com:8000/live  ');
      expect(httpResult.isValid, isTrue);
      expect(httpResult.url, 'http://example.com:8000/live');

      final httpsResult = validateStreamUrl(
        'https://radio.example.org/stream.mp3',
      );
      expect(httpsResult.isValid, isTrue);
      expect(httpsResult.url, 'https://radio.example.org/stream.mp3');
    });

    test('rejects empty and malformed input', () {
      expect(validateStreamUrl('').error, 'Enter a stream URL');
      expect(validateStreamUrl('   ').error, 'Enter a stream URL');
      expect(
        validateStreamUrl('http://exa mple.com/live').error,
        'URL must not contain spaces',
      );
      expect(validateStreamUrl('http://').error, 'Invalid URL: missing host');
      expect(
        validateStreamUrl('example.com/live').error,
        'URL must start with http:// or https://',
      );
    });

    test('rejects non-http schemes', () {
      for (final input in [
        'ftp://example.com/live',
        'file:///tmp/a.mp3',
        'javascript:alert(1)',
      ]) {
        final r = validateStreamUrl(input);
        expect(r.isValid, isFalse);
        expect(r.error, 'Only http:// and https:// stream URLs are supported');
      }
    });

    test('isStreamUrl detects stream URLs', () {
      expect(isStreamUrl('http://example.com/live'), isTrue);
      expect(isStreamUrl('HTTPS://example.com/live'), isTrue);
      expect(isStreamUrl('/music/song.mp3'), isFalse);
      expect(isStreamUrl('assets/demo_retro.wav'), isFalse);
      expect(isStreamUrl('http://'), isFalse);
      expect(isStreamUrl(''), isFalse);
    });
  });

  group('Track stream model', () {
    test('fromStreamUrl derives title from host and marks stream', () {
      final t = Track.fromStreamUrl('https://radio.example.com/live.mp3');
      expect(t.isStream, isTrue);
      expect(t.isAsset, isFalse);
      expect(t.title, 'radio.example.com');
      expect(t.artist, 'Unknown Artist');
      expect(t.displayTitle, 'radio.example.com');
      expect(t.duration, isNull);
    });

    test('fromStreamUrl uses and splits playlist title', () {
      final t = Track.fromStreamUrl(
        'http://example.com/live',
        title: 'Jazz FM - Smooth Jazz',
      );
      expect(t.artist, 'Jazz FM');
      expect(t.title, 'Smooth Jazz');
      expect(t.displayTitle, 'Jazz FM - Smooth Jazz');
    });

    test('stream entries JSON round-trip without changing local tracks', () {
      final stream = Track.fromStreamUrl(
        'https://example.com/live',
        title: 'Station One',
      );
      final json = stream.toJson();
      expect(json['isStream'], isTrue);
      final restored = Track.fromJson(json);
      expect(restored.isStream, isTrue);
      expect(restored.path, stream.path);
      expect(restored.title, 'Station One');

      final local = Track(
        id: 'l',
        title: 'Song',
        artist: 'Artist',
        path: '/music/song.mp3',
      );
      final localJson = local.toJson();
      expect(localJson.containsKey('isStream'), isFalse);
      expect(Track.fromJson(localJson).isStream, isFalse);
    });

    test('fromJson recognises legacy http paths as streams', () {
      final t = Track.fromJson({
        'id': 'x',
        'title': 'Old Radio',
        'artist': 'Unknown Artist',
        'path': 'http://example.com/stream',
      });
      expect(t.isStream, isTrue);
    });
  });

  group('ICY metadata', () {
    test('parses headers case-insensitively', () {
      final h = IcyHeaders.fromHttpHeaders({
        'ICY-MetaInt': '16000',
        'Icy-Name': ' Test Radio ',
        'icy-genre': 'Jazz',
        'ICY-BR': '128',
        'Content-Type': 'audio/mpeg',
      });
      expect(h.metaInt, 16000);
      expect(h.hasMetadata, isTrue);
      expect(h.name, 'Test Radio');
      expect(h.genre, 'Jazz');
      expect(h.bitrateKbps, 128);
      expect(h.contentType, 'audio/mpeg');
    });

    test('missing or invalid metaInt means no metadata', () {
      final h = IcyHeaders.fromHttpHeaders({'icy-br': '0'});
      expect(h.metaInt, 0);
      expect(h.hasMetadata, isFalse);
      expect(h.bitrateKbps, isNull);
    });

    test('parses StreamTitle with and without artist', () {
      final withArtist = parseIcyMetadataBlock(
        Uint8List.fromList(
          utf8.encode("StreamTitle='Daft Punk - One More Time';"),
        ),
      )!;
      expect(withArtist.artist, 'Daft Punk');
      expect(withArtist.title, 'One More Time');
      expect(withArtist.displayTitle, 'Daft Punk - One More Time');

      final titleOnly = parseIcyMetadataBlock(
        Uint8List.fromList(utf8.encode("StreamTitle='Live at the BBC';")),
      )!;
      expect(titleOnly.artist, '');
      expect(titleOnly.title, 'Live at the BBC');
      expect(titleOnly.displayTitle, 'Live at the BBC');

      final withUrl = parseIcyMetadataBlock(
        Uint8List.fromList(
          utf8.encode(
            "StreamTitle='A - B';StreamUrl='https://example.com';\u0000\u0000",
          ),
        ),
      )!;
      expect(withUrl.streamUrl, 'https://example.com');
    });

    test('ignores empty or padded-only blocks', () {
      expect(parseIcyMetadataBlock(Uint8List(0)), isNull);
      expect(parseIcyMetadataBlock(Uint8List(16)), isNull);
      expect(
        parseIcyMetadataBlock(
          Uint8List.fromList(utf8.encode("StreamTitle='';\u0000\u0000")),
        ),
        isNull,
      );
    });

    test('falls back to latin1 for non-UTF-8 metadata', () {
      final bytes = <int>[
        ...latin1.encode("StreamTitle='Caf"),
        0xE9,
        ...latin1.encode(" - Tune';"),
      ];
      final meta = parseIcyMetadataBlock(Uint8List.fromList(bytes))!;
      expect(meta.artist, 'Café');
      expect(meta.title, 'Tune');
    });

    test('stripper passes bytes through when metaInt is zero', () {
      final stripper = IcyMetadataStripper(metaInt: 0);
      final chunk = Uint8List.fromList([1, 2, 3, 4]);
      final result = stripper.add(chunk);
      expect(result.audio, [1, 2, 3, 4]);
      expect(result.metadata, isEmpty);
    });

    test('strips interleaved metadata regardless of chunk boundaries', () {
      final audio = List<int>.generate(25, (i) => i + 1);
      final wire = _icyWire(
        audio,
        metaInt: 8,
        titles: ['Artist One - Song One', null, 'Artist Two - Song Two'],
      );

      // Whole buffer at once.
      final whole = IcyMetadataStripper(metaInt: 8).add(wire);
      expect(whole.audio, audio);
      expect(whole.metadata.map((m) => m.displayTitle), [
        'Artist One - Song One',
        'Artist Two - Song Two',
      ]);

      // Byte-by-byte delivery across every state transition.
      final stripper = IcyMetadataStripper(metaInt: 8);
      final out = <int>[];
      final metas = <IcyMetadata>[];
      for (final b in wire) {
        final r = stripper.add([b]);
        out.addAll(r.audio);
        metas.addAll(r.metadata);
      }
      expect(out, audio);
      expect(metas.map((m) => m.displayTitle), [
        'Artist One - Song One',
        'Artist Two - Song Two',
      ]);
    });
  });

  group('RadioStreamSession', () {
    test(
      'streams audio, strips metadata and reports headers/statuses',
      () async {
        final audio = List<int>.generate(16, (i) => i + 1);
        final wire = _icyWire(audio, metaInt: 8, titles: ['Artist - Song']);
        final statuses = <RadioStreamStatus>[];
        final audios = <int>[];
        final metas = <IcyMetadata>[];
        IcyHeaders? headers;
        Map<String, String>? sentHeaders;
        final playing = Completer<void>();
        final stream = StreamController<List<int>>();
        addTearDown(stream.close);

        final session = RadioStreamSession(
          onAudio: audios.addAll,
          onStatus: (s) {
            statuses.add(s);
            if (s.state == RadioState.playing && !playing.isCompleted) {
              playing.complete();
            }
          },
          onMetadata: metas.add,
          onHeaders: (h) => headers = h,
          clientFactory: () => MockClient.streaming((request, body) async {
            sentHeaders = Map.of(request.headers);
            return http.StreamedResponse(
              stream.stream,
              200,
              headers: {
                'icy-metaint': '8',
                'icy-name': 'Test FM',
                'icy-br': '128',
                'content-type': 'audio/mpeg',
              },
            );
          }),
          config: const RadioStreamConfig(
            stallTimeout: Duration(seconds: 5),
            stableDuration: Duration(seconds: 5),
          ),
        );

        session.start('https://example.com/live');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        stream.add(wire);
        await playing.future.timeout(const Duration(seconds: 2));

        expect(
          sentHeaders?['Icy-MetaData'] ?? sentHeaders?['icy-metadata'],
          '1',
        );
        expect(headers?.name, 'Test FM');
        expect(headers?.metaInt, 8);
        expect(headers?.bitrateKbps, 128);
        expect(metas.single.displayTitle, 'Artist - Song');
        expect(audios, audio);
        expect(statuses.first.state, RadioState.connecting);
        expect(statuses.map((s) => s.state), contains(RadioState.buffering));
        expect(statuses.map((s) => s.state), contains(RadioState.playing));
        session.stop();
      },
    );

    test('reconnects with backoff after the stream ends', () async {
      var requests = 0;
      final statuses = <RadioStreamStatus>[];
      final audios = <int>[];
      var resets = 0;
      final controllers = <StreamController<List<int>>>[];
      final playingAgain = Completer<void>();

      final session = RadioStreamSession(
        onAudio: audios.addAll,
        onStatus: (s) {
          statuses.add(s);
          if (requests >= 2 &&
              s.state == RadioState.playing &&
              !playingAgain.isCompleted) {
            playingAgain.complete();
          }
        },
        onMetadata: (_) {},
        onStreamReset: () => resets++,
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          if (requests == 1) {
            return http.StreamedResponse(
              Stream.value(<int>[1, 2, 3, 4]),
              200,
              headers: {'icy-metaint': '0'},
            );
          }
          final ctrl = StreamController<List<int>>();
          controllers.add(ctrl);
          ctrl.add(<int>[5, 6, 7, 8]);
          return http.StreamedResponse(
            ctrl.stream,
            200,
            headers: {'icy-metaint': '0'},
          );
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 10),
          maxBackoff: Duration(milliseconds: 50),
          maxRetries: 3,
          stallTimeout: Duration(seconds: 5),
          stableDuration: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      await playingAgain.future.timeout(const Duration(seconds: 2));

      expect(requests, 2);
      expect(resets, 1);
      expect(audios, [1, 2, 3, 4, 5, 6, 7, 8]);
      final retry = statuses.firstWhere(
        (s) => s.state == RadioState.reconnecting,
      );
      expect(retry.attempt, 1);
      expect(retry.retryIn, const Duration(milliseconds: 10));
      expect(retry.message, contains('attempt 1/3'));

      session.stop();
      for (final c in controllers) {
        await c.close();
      }
    });

    test('gives up with an error after maxRetries', () async {
      var requests = 0;
      final statuses = <RadioStreamStatus>[];
      final error = Completer<RadioStreamStatus>();

      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: (s) {
          statuses.add(s);
          if (s.state == RadioState.error && !error.isCompleted) {
            error.complete(s);
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          throw const SocketException('Connection refused');
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 5),
          maxBackoff: Duration(milliseconds: 20),
          maxRetries: 2,
          connectTimeout: Duration(seconds: 1),
          stallTimeout: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      final err = await error.future.timeout(const Duration(seconds: 2));

      expect(requests, 3); // initial attempt + 2 retries
      expect(err.message, contains('Connection refused'));
      expect(
        statuses
            .where((s) => s.state == RadioState.reconnecting)
            .map((s) => s.attempt),
        [1, 2],
      );
      expect(statuses.last.state, RadioState.error);
    });

    test('does not retry permanent HTTP errors', () async {
      var requests = 0;
      final error = Completer<RadioStreamStatus>();
      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: (s) {
          if (s.state == RadioState.error && !error.isCompleted) {
            error.complete(s);
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          return http.StreamedResponse(
            const Stream<List<int>>.empty(),
            404,
            headers: const {},
          );
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 5),
          maxRetries: 3,
        ),
      );

      session.start('http://example.com/missing');
      final err = await error.future.timeout(const Duration(seconds: 2));

      expect(requests, 1);
      expect(err.message, 'Stream unavailable (HTTP 404)');
    });

    test('retries HTTP 5xx responses', () async {
      var requests = 0;
      final playing = Completer<void>();
      final ctrl = StreamController<List<int>>();
      addTearDown(ctrl.close);
      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: (s) {
          if (s.state == RadioState.playing && !playing.isCompleted) {
            playing.complete();
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          if (requests == 1) {
            return http.StreamedResponse(
              const Stream<List<int>>.empty(),
              503,
              headers: const {},
            );
          }
          ctrl.add(<int>[1, 2, 3, 4]);
          return http.StreamedResponse(
            ctrl.stream,
            200,
            headers: {'icy-metaint': '0'},
          );
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 5),
          maxRetries: 2,
          stallTimeout: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      await playing.future.timeout(const Duration(seconds: 2));
      expect(requests, 2);
      session.stop();
    });

    test('stop cancels a pending reconnect', () async {
      var requests = 0;
      final reconnecting = Completer<void>();
      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: (s) {
          if (s.state == RadioState.reconnecting && !reconnecting.isCompleted) {
            reconnecting.complete();
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          return http.StreamedResponse(
            Stream.value(<int>[]),
            200,
            headers: const {},
          );
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 60),
          maxRetries: 3,
          stallTimeout: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      await reconnecting.future.timeout(const Duration(seconds: 2));
      session.stop();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(requests, 1);
    });

    test('pauseReading pauses delivery until resumeReading', () async {
      final ctrl = StreamController<List<int>>();
      addTearDown(ctrl.close);
      final audios = <int>[];
      final connected = Completer<void>();
      final session = RadioStreamSession(
        onAudio: audios.addAll,
        onStatus: (s) {
          if (s.state == RadioState.buffering && !connected.isCompleted) {
            connected.complete();
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          return http.StreamedResponse(
            ctrl.stream,
            200,
            headers: {'icy-metaint': '0'},
          );
        }),
        config: const RadioStreamConfig(
          stallTimeout: Duration(seconds: 5),
          stableDuration: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      await connected.future.timeout(const Duration(seconds: 2));
      session.pauseReading();
      ctrl.add(<int>[1, 2, 3]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(audios, isEmpty);
      session.resumeReading();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(audios, [1, 2, 3]);
      session.stop();
    });

    test('stall timeout triggers a reconnect', () async {
      var requests = 0;
      final firstController = StreamController<List<int>>();
      final secondController = StreamController<List<int>>();
      addTearDown(firstController.close);
      addTearDown(secondController.close);
      final reconnecting = Completer<void>();
      final playing = Completer<void>();

      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: (s) {
          if (s.state == RadioState.reconnecting && !reconnecting.isCompleted) {
            reconnecting.complete();
          }
          if (requests >= 2 &&
              s.state == RadioState.playing &&
              !playing.isCompleted) {
            playing.complete();
          }
        },
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          if (requests == 1) {
            return http.StreamedResponse(
              firstController.stream,
              200,
              headers: {'icy-metaint': '0'},
            );
          }
          secondController.add(<int>[9, 8, 7, 6]);
          return http.StreamedResponse(
            secondController.stream,
            200,
            headers: {'icy-metaint': '0'},
          );
        }),
        config: const RadioStreamConfig(
          initialBackoff: Duration(milliseconds: 5),
          maxRetries: 2,
          stallTimeout: Duration(milliseconds: 30),
          stableDuration: Duration(seconds: 5),
        ),
      );

      session.start('http://example.com/live');
      await reconnecting.future.timeout(const Duration(seconds: 2));
      await playing.future.timeout(const Duration(seconds: 2));
      expect(requests, 2);
      session.stop();
    });

    test('invalid URL emits an error without connecting', () async {
      var requests = 0;
      final statuses = <RadioStreamStatus>[];
      final session = RadioStreamSession(
        onAudio: (_) {},
        onStatus: statuses.add,
        onMetadata: (_) {},
        clientFactory: () => MockClient.streaming((request, body) async {
          requests++;
          return http.StreamedResponse(const Stream<List<int>>.empty(), 200);
        }),
      );
      session.start('ftp://example.com/live');
      expect(requests, 0);
      expect(statuses.single.state, RadioState.error);
      expect(
        statuses.single.message,
        'Only http:// and https:// stream URLs are supported',
      );
    });

    test('radioReconnectDelay grows exponentially and caps', () {
      expect(radioReconnectDelay(1), const Duration(seconds: 1));
      expect(radioReconnectDelay(2), const Duration(seconds: 2));
      expect(radioReconnectDelay(3), const Duration(seconds: 4));
      expect(radioReconnectDelay(6), const Duration(seconds: 30));
      expect(radioReconnectDelay(20), const Duration(seconds: 30));
      expect(
        radioReconnectDelay(
          1,
          initial: Duration(milliseconds: 250),
          max: Duration(milliseconds: 1000),
        ),
        const Duration(milliseconds: 250),
      );
    });
  });

  group('Playlist streams', () {
    test('M3U and PLS entries keep stream URLs intact', () {
      final m3u =
          '#EXTM3U\n'
          '#EXTINF:-1,Station One\n'
          'https://example.com/one.mp3\n'
          '#EXTINF:60,Local Song\n'
          'song.mp3\n';
      final entries = parsePlaylistEntries(
        m3u,
        baseDir: '/playlists',
        fileName: 'radio.m3u',
      );
      expect(entries, hasLength(2));
      expect(entries[0].path, 'https://example.com/one.mp3');
      expect(entries[0].isStream, isTrue);
      expect(entries[0].title, 'Station One');
      expect(entries[1].path, p.normalize('/playlists/song.mp3'));
      expect(entries[1].isStream, isFalse);

      final pls =
          '[playlist]\n'
          'File1=http://example.com/two\n'
          'Title1=Station Two\n'
          'Length1=-1\n'
          'File2=relative.mp3\n'
          'NumberOfEntries=2\n';
      final plsEntries = parsePlaylistEntries(pls, baseDir: '/playlists');
      expect(plsEntries[0].path, 'http://example.com/two');
      expect(plsEntries[0].title, 'Station Two');
      expect(plsEntries[0].isStream, isTrue);
      expect(plsEntries[1].path, p.normalize('/playlists/relative.mp3'));
    });

    test('isPlaylistEntryAvailable keeps streams and existing files', () {
      final stream = const PlaylistEntry(path: 'https://example.com/live');
      final local = const PlaylistEntry(path: '/music/song.mp3');
      expect(
        isPlaylistEntryAvailable(stream, fileExists: (_) => false),
        isTrue,
      );
      expect(isPlaylistEntryAvailable(local, fileExists: (_) => true), isTrue);
      expect(
        isPlaylistEntryAvailable(local, fileExists: (_) => false),
        isFalse,
      );
    });

    test('export keeps stream URLs unchanged', () {
      final baseDir = p.join(
        p.rootPrefix(Directory.current.absolute.path),
        'pl',
      );
      final stream = Track.fromStreamUrl(
        'https://example.com/live',
        title: 'Station',
      );
      final m3u = buildM3u([stream], baseDir: baseDir);
      expect(m3u, contains('\nhttps://example.com/live\n'));
      expect(m3u, contains('#EXTINF:-1,Station'));
      final pls = buildPls([stream], baseDir: baseDir);
      expect(pls, contains('File1=https://example.com/live'));
      expect(pls, contains('Length1=-1'));
    });

    test('addEntries creates stream tracks without probing files', () async {
      final c = await _testController();
      c.clearPlaylist();
      c.addEntries([
        const PlaylistEntry(
          path: 'https://example.com/live.mp3',
          title: 'Jazz FM - Smooth Jazz',
        ),
        const PlaylistEntry(path: 'http://example.com/other'),
      ]);
      expect(c.playlist, hasLength(2));
      final first = c.playlist[0];
      expect(first.isStream, isTrue);
      expect(first.artist, 'Jazz FM');
      expect(first.title, 'Smooth Jazz');
      expect(first.duration, isNull);
      final second = c.playlist[1];
      expect(second.isStream, isTrue);
      expect(second.title, 'example.com');
      expect(c.missingFileIndices(), isEmpty);

      // Duplicate stream URLs are ignored, and case is significant.
      c.addEntries([
        const PlaylistEntry(path: 'https://example.com/live.mp3'),
        const PlaylistEntry(path: 'https://example.com/Live.mp3'),
      ]);
      expect(c.playlist, hasLength(3));
    });

    test('stream entries survive persistence and restore', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      c.clearPlaylist();
      c.addEntries([
        const PlaylistEntry(path: 'https://example.com/live', title: 'Station'),
      ]);
      final raw = prefs.getString('playlist');
      expect(raw, contains('"isStream":true'));

      final restored = PlayerController(prefs, bindAudio: false);
      expect(restored.playlist, hasLength(1));
      expect(restored.playlist.single.isStream, isTrue);
      expect(restored.playlist.single.path, 'https://example.com/live');
      expect(restored.playlist.single.title, 'Station');
    });
  });

  group('PlayerController radio integration', () {
    test('openStreamUrl validates, dedupes and plays', () async {
      final c = await _testController();
      final before = c.playlist.length;
      expect(await c.openStreamUrl('not a url'), isFalse);
      expect(c.playlist.length, before);
      expect(c.lastError, isNotNull);

      expect(await c.openStreamUrl('https://example.com/live.mp3'), isTrue);
      expect(c.playlist.length, before + 1);
      expect(c.playlist.last.isStream, isTrue);
      expect(c.currentIndex, c.playlist.length - 1);
      expect(c.playing, isTrue);
      expect(c.radioState, RadioState.playing);
      expect(c.duration, Duration.zero);

      // Same URL reuses the existing entry.
      expect(await c.openStreamUrl(' https://example.com/live.mp3 '), isTrue);
      expect(c.playlist.length, before + 1);
    });

    test('stream pause, stop, seek and prev/next behaviour', () async {
      final c = await _testController();
      c.clearPlaylist();
      c.addEntries([
        const PlaylistEntry(path: 'https://example.com/one', title: 'One'),
        const PlaylistEntry(path: 'https://example.com/two', title: 'Two'),
      ]);
      await c.playIndex(0);
      expect(c.playing, isTrue);
      expect(c.isStreamTrack, isTrue);

      await c.pause();
      expect(c.playing, isFalse);
      expect(c.playbackStatus, PlaybackStatus.paused);
      await c.playOrResume();
      expect(c.playing, isTrue);

      // Seeking is a no-op on live streams.
      await c.seek(const Duration(seconds: 30));
      expect(c.position, Duration.zero);

      // Previous always moves to the previous entry (no restart-seek).
      await c.previous();
      expect(c.currentIndex, 1);
      expect(c.playlist[c.currentIndex].path, 'https://example.com/two');

      await c.next();
      expect(c.currentIndex, 0);

      await c.stop();
      expect(c.playing, isFalse);
      expect(c.radioState, RadioState.idle);
      expect(c.playbackStatus, PlaybackStatus.stopped);
    });

    test('now-playing title and status reflect ICY metadata', () async {
      final c = await _testController();
      c.clearPlaylist();
      c.addEntries([
        const PlaylistEntry(path: 'https://example.com/live', title: 'Station'),
      ]);
      await c.playIndex(0);
      expect(c.nowPlayingTitle, 'Station');
      expect(c.radioStatusText, isNull);

      c.streamMetadata = const IcyMetadata(title: 'Song', artist: 'Artist');
      expect(c.nowPlayingTitle, 'Artist - Song');
      expect(c.nowPlayingArtist, 'Artist');

      c.radioState = RadioState.buffering;
      expect(c.radioStatusText, 'Buffering...');
      c.radioState = RadioState.reconnecting;
      c.radioStatusMessage = 'Reconnecting in 2s (attempt 1/5)';
      expect(c.radioStatusText, 'Reconnecting in 2s (attempt 1/5)');
    });

    test('WindowTitleSync uses ICY now-playing metadata', () async {
      final c = await _testController();
      c.clearPlaylist();
      c.addEntries([
        const PlaylistEntry(path: 'https://example.com/live', title: 'Station'),
      ]);
      final titles = <String>[];
      final sync = WindowTitleSync(c, setTitle: (t) async => titles.add(t));
      addTearDown(sync.dispose);
      await c.playIndex(0);
      await Future<void>.delayed(Duration.zero);
      expect(titles.last, 'Station - amplayer');

      c.streamMetadata = const IcyMetadata(title: 'Song', artist: 'Artist');
      c.radioState = RadioState.playing;
      // Trigger a controller notification without changing the track.
      c.setVolume(c.volume);
      await Future<void>.delayed(Duration.zero);
      expect(titles.last, 'Artist - Song - amplayer');
    });

    test('history treats stream URLs as available', () async {
      final c = await _testController();
      c.clearPlaylist();
      await c.openStreamUrl('https://example.com/live');
      expect(c.history, isNotEmpty);
      expect(HistoryStore.isPathMissing('https://example.com/live'), isFalse);
      expect(
        c.addEntryToPlaylist(
          path: 'https://example.com/live',
          title: 'Station',
          artist: 'Unknown Artist',
        ),
        isFalse,
      );
    });
  });
}
