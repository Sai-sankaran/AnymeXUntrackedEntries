import 'dart:convert';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/database/kv_helper.dart';

import '../../models/local_sync/local_sync_record.dart';

/// Stores Local Sync metadata beside the canonical OfflineMedia library row.
///
/// The companion key is keyed by the app-owned local media ID, never by an
/// extension URL or remote tracker ID. It is included explicitly in .anymex
/// backups by BackupRestoreService (rather than relying on extension settings
/// backup being selected).
class LocalSyncMetadataStore {
  const LocalSyncMetadataStore();

  static String storageKeyFor(String localMediaId) =>
      '${DynamicKeys.localSyncMetadata.name}_$localMediaId';

  LocalSyncRecord? read(String localMediaId) {
    if (localMediaId.trim().isEmpty) return null;

    final raw =
        DynamicKeys.localSyncMetadata.get<String?>(localMediaId, null);
    if (raw == null || raw.trim().isEmpty) return null;

    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw FormatException(
        'Local Sync metadata for $localMediaId is not a JSON object.',
      );
    }

    return LocalSyncRecord.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<void> save(LocalSyncRecord record) async {
    if (record.localMediaId.isEmpty) {
      throw ArgumentError.value(
        record.localMediaId,
        'record.localMediaId',
        'Local media ID cannot be empty.',
      );
    }

    await KvHelper.setAsync(
      storageKeyFor(record.localMediaId),
      jsonEncode(record.toJson()),
    );
  }

  Future<void> delete(String localMediaId) async {
    if (localMediaId.trim().isEmpty) return;
    await KvHelper.removeAsync(storageKeyFor(localMediaId));
  }
}
