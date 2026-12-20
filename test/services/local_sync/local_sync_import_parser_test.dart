import 'dart:convert';

import 'package:anymex/models/local_sync/local_sync_record.dart';
import 'package:anymex/services/local_sync/local_sync_import_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalSyncImportParser', () {
    const parser = LocalSyncImportParser();

    test('parses MAL-Sync manga entries without losing source hints', () {
      final export = jsonEncode({
        'local://MangaFire/manga/abc123': {
          'name': 'Example Manga',
          'tags': 'cool, check now',
          'sUrl': 'https://mangafire.to/title/abc123-example-manga',
          'image': 'https://cdn.example/cover.jpg',
          'progress': 42,
          'volumeprogress': 3,
          'score': 8,
          'status': 1,
        },
      });

      final result = parser.parse(export);

      expect(result.isValid, isTrue);
      expect(result.records, hasLength(1));
      expect(result.mangaCount, 1);
      expect(result.animeCount, 0);

      final record = result.records.single;
      expect(record.mediaType, LocalSyncMediaType.manga);
      expect(record.provider, 'MangaFire');
      expect(record.providerItemId, 'abc123');
      expect(record.name, 'Example Manga');
      expect(record.tags, 'cool, check now');
      expect(record.sourceUrl, 'https://mangafire.to/title/abc123-example-manga');
      expect(record.imageUrl, 'https://cdn.example/cover.jpg');
      expect(record.progress, 42);
      expect(record.volumeProgress, 3);
      expect(record.score, 8);
      expect(record.localStatus, LocalSyncStatus.reading);
      expect(record.localMediaId, startsWith('untracked::manga::'));
    });

    test('parses anime and manga without coercing media type', () {
      final export = jsonEncode({
        'local://AllAnime/anime/show-1': {
          'name': 'Anime title',
          'progress': 5,
          'status': 2,
        },
        'local://AllAnime/manga/manga-1': {
          'name': 'Manga title',
          'progress': 7,
          'status': 6,
        },
      });

      final result = parser.parse(export);

      expect(result.isValid, isTrue);
      expect(result.animeCount, 1);
      expect(result.mangaCount, 1);
      expect(
        result.records.map((e) => e.mediaType).toList(),
        [LocalSyncMediaType.anime, LocalSyncMediaType.manga],
      );
      expect(result.records.first.localStatus, LocalSyncStatus.completed);
      expect(result.records.last.localStatus, LocalSyncStatus.planToRead);
    });

    test('keeps unknown MAL-Sync statuses rather than guessing', () {
      final record = LocalSyncRecord.fromMalSyncEntry(
        'local://Comix/manga/xyz',
        {'name': 'Unknown status', 'status': 99},
      );

      expect(record.statusCode, 99);
      expect(record.localStatus, LocalSyncStatus.unknown);
    });

    test('reports malformed entries and refuses a partial import', () {
      final export = jsonEncode({
        'local://MangaFire/manga/good': {'name': 'Good'},
        'local://MangaFire/other/bad': {'name': 'Unsupported type'},
      });

      final result = parser.parse(export);

      expect(result.records, hasLength(1));
      expect(result.issues, hasLength(1));
      expect(result.isValid, isFalse);
    });

    test('maps MAL-Sync rewatching/considering to local equivalents', () {
      final rewatching = LocalSyncRecord.fromMalSyncEntry(
        'local://Comix/manga/re-read',
        {'name': 'Re-read', 'status': 23},
      );
      final considering = LocalSyncRecord.fromMalSyncEntry(
        'local://Comix/manga/consider',
        {'name': 'Considering', 'status': 24},
      );

      expect(rewatching.localStatus, LocalSyncStatus.reading);
      expect(considering.localStatus, LocalSyncStatus.planToRead);
    });

    test('rejects non-JSON and non-object roots', () {
      expect(parser.parse('not json').isValid, isFalse);
      expect(parser.parse(jsonEncode([1, 2, 3])).isValid, isFalse);
    });

    test('uses deterministic IDs and round-trips metadata', () {
      final first = LocalSyncRecord.fromMalSyncEntry(
        'local://MangaFire/manga/same-key',
        {'name': 'Same'},
      );
      final second = LocalSyncRecord.fromMalSyncEntry(
        'local://MangaFire/manga/same-key',
        {'name': 'Changed title'},
      );

      expect(first.localMediaId, second.localMediaId);

      final linked = first.copyWith(
        extensionSourceId: 'source-123',
        extensionSourceName: 'Manga source',
        extensionItemUrl: 'https://source.example/manga/123',
        extensionLinkedAt: '2026-12-20T00:00:00.000Z',
      );
      final restored = LocalSyncRecord.fromJson(linked.toJson());

      expect(restored.localMediaId, first.localMediaId);
      expect(restored.hasExtensionLink, isTrue);
      expect(restored.extensionSourceId, 'source-123');
      expect(restored.extensionItemUrl, 'https://source.example/manga/123');
    });
  });
}
