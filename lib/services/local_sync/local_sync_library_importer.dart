import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/database/isar_models/offline_media.dart';
import 'package:anymex/models/local_sync/local_sync_record.dart';
import 'package:anymex/services/local_sync/local_sync_import_parser.dart';
import 'package:anymex/services/local_sync/local_sync_metadata_store.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;

/// Result of importing one validated MAL-Sync export.
class LocalSyncLibraryImportSummary {
  final int importedCount;
  final int alreadyPresentCount;
  final int metadataCreatedCount;
  final int sourceHintsCount;
  final int animeCount;
  final int mangaCount;

  const LocalSyncLibraryImportSummary({
    required this.importedCount,
    required this.alreadyPresentCount,
    required this.metadataCreatedCount,
    required this.sourceHintsCount,
    required this.animeCount,
    required this.mangaCount,
  });

  int get totalCount => importedCount + alreadyPresentCount;
}

class LocalSyncImportValidationException implements Exception {
  final List<LocalSyncImportIssue> issues;

  const LocalSyncImportValidationException(this.issues);

  @override
  String toString() {
    final details = issues
        .map((issue) => issue.key.isEmpty
            ? issue.message
            : '${issue.key}: ${issue.message}')
        .join('\n');
    return 'MAL-Sync export validation failed:\n$details';
  }
}

/// Imports MAL-Sync Local Sync records into AnymeX's existing OfflineMedia
/// library. It deliberately does not create tracker bindings or extension
/// links: MAL-Sync's sUrl is retained as a source hint for a later link flow.
class LocalSyncLibraryImporter {
  final OfflineStorageController storage;
  final LocalSyncImportParser parser;
  final LocalSyncMetadataStore metadataStore;

  const LocalSyncLibraryImporter({
    required this.storage,
    this.parser = const LocalSyncImportParser(),
    this.metadataStore = const LocalSyncMetadataStore(),
  });

  LocalSyncImportResult preview(String content) => parser.parse(content);

  /// Creates a single metadata-only Local Sync entry. Its identity is
  /// app-owned and is not an AniList/MAL ID or a filesystem local:: path.
  Future<void> createRecord(
    LocalSyncRecord record, {
    String listName = 'Default',
  }) async {
    if (record.name.trim().isEmpty) {
      throw ArgumentError.value(record.name, 'record.name', 'Title is required.');
    }

    final type = _toItemType(record);
    final localId = record.localMediaId;
    final existing = storage.getMediaById(localId);
    final existingMetadata = metadataStore.readSafe(localId);

    await storage.addCustomList(listName, mediaType: type);
    if (existing == null) {
      await storage.addMediaToLibrary(_toOfflineMedia(record, type));
    }
    if (existingMetadata == null) {
      await metadataStore.save(record);
    }
    await storage.addMediaToList(listName, localId, mediaType: type);
  }

  Future<LocalSyncLibraryImportSummary> importText(
    String content, {
    String listName = 'Default',
  }) async {
    final parsed = parser.parse(content);
    if (!parsed.isValid) {
      throw LocalSyncImportValidationException(parsed.issues);
    }

    final records = parsed.records;

    // Read every existing row/metadata record before the first write. A
    // malformed saved sidecar must not cause a half-imported file.
    final existingRows = <String, bool>{};
    final existingMetadata = <String, LocalSyncRecord?>{};
    for (final record in records) {
      existingRows[record.localMediaId] =
          storage.getMediaById(record.localMediaId) != null;
      existingMetadata[record.localMediaId] =
          metadataStore.read(record.localMediaId);
    }

    final requiredLists = records
        .map(_toItemType)
        .toSet();
    for (final type in requiredLists) {
      await storage.addCustomList(listName, mediaType: type);
    }

    var importedCount = 0;
    var alreadyPresentCount = 0;
    var metadataCreatedCount = 0;
    var sourceHintsCount = 0;

    for (final record in records) {
      final localId = record.localMediaId;
      final type = _toItemType(record);

      if (existingRows[localId] == false) {
        await storage.addMediaToLibrary(_toOfflineMedia(record, type));
        importedCount++;
      } else {
        alreadyPresentCount++;
      }

      if (existingMetadata[localId] == null) {
        await metadataStore.save(record);
        metadataCreatedCount++;
      }

      await storage.addMediaToList(
        listName,
        localId,
        mediaType: type,
      );

      if ((record.sourceUrl?.isNotEmpty ?? false)) {
        sourceHintsCount++;
      }
    }

    return LocalSyncLibraryImportSummary(
      importedCount: importedCount,
      alreadyPresentCount: alreadyPresentCount,
      metadataCreatedCount: metadataCreatedCount,
      sourceHintsCount: sourceHintsCount,
      animeCount: parsed.animeCount,
      mangaCount: parsed.mangaCount,
    );
  }

  static ItemType _toItemType(LocalSyncRecord record) =>
      record.mediaType == LocalSyncMediaType.anime
          ? ItemType.anime
          : ItemType.manga;

  static OfflineMedia _toOfflineMedia(
    LocalSyncRecord record,
    ItemType type,
  ) {
    // MAL-Sync's status/progress are personal list state, not publication
    // metadata. Keep status unset and preserve those values in the sidecar.
    return OfflineMedia(
      mediaId: record.localMediaId,
      name: record.name,
      english: record.name,
      jname: record.name,
      japanese: record.name,
      poster: record.imageUrl ?? '',
      type: type == ItemType.anime ? 'ANIME' : 'MANGA',
      serviceIndex: ServicesType.extensions.index,
      mediaTypeIndex: type.index,
      readChapters: type == ItemType.manga ? [] : null,
      watchedEpisodes: type == ItemType.anime ? [] : null,
    );
  }
}
