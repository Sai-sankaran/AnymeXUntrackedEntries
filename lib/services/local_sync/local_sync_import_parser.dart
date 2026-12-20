import 'dart:convert';

import '../../models/local_sync/local_sync_record.dart';

class LocalSyncImportIssue {
  final String key;
  final String message;

  const LocalSyncImportIssue({
    required this.key,
    required this.message,
  });
}

class LocalSyncImportResult {
  final List<LocalSyncRecord> records;
  final List<LocalSyncImportIssue> issues;

  const LocalSyncImportResult({
    required this.records,
    required this.issues,
  });

  bool get isValid => issues.isEmpty && records.isNotEmpty;

  int get mangaCount => records
      .where((record) => record.mediaType == LocalSyncMediaType.manga)
      .length;

  int get animeCount => records
      .where((record) => record.mediaType == LocalSyncMediaType.anime)
      .length;
}

/// Parses the JSON-text export produced by MAL-Sync Local Sync.
///
/// This class has no database side effects. Callers must review [issues] and
/// show an import preview before persisting any [records].
class LocalSyncImportParser {
  const LocalSyncImportParser();

  LocalSyncImportResult parse(String content) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (error) {
      return LocalSyncImportResult(
        records: const [],
        issues: [
          LocalSyncImportIssue(key: '', message: 'Invalid JSON: ${error.message}'),
        ],
      );
    }

    if (decoded is! Map) {
      return const LocalSyncImportResult(
        records: [],
        issues: [
          LocalSyncImportIssue(
            key: '',
            message: 'Expected a JSON object keyed by local:// URLs.',
          ),
        ],
      );
    }

    final records = <LocalSyncRecord>[];
    final issues = <LocalSyncImportIssue>[];
    final seenLocalIds = <String>{};

    for (final entry in decoded.entries) {
      final key = entry.key.toString();
      if (entry.value is! Map) {
        issues.add(LocalSyncImportIssue(
          key: key,
          message: 'Entry value must be a JSON object.',
        ));
        continue;
      }

      try {
        final record = LocalSyncRecord.fromMalSyncEntry(
          key,
          Map<String, dynamic>.from(entry.value as Map),
        );

        if (!seenLocalIds.add(record.localMediaId)) {
          issues.add(LocalSyncImportIssue(
            key: key,
            message: 'Duplicate local identity in import file.',
          ));
          continue;
        }

        records.add(record);
      } on FormatException catch (error) {
        issues.add(LocalSyncImportIssue(
          key: key,
          message: error.message.toString(),
        ));
      } catch (error) {
        issues.add(LocalSyncImportIssue(
          key: key,
          message: error.toString(),
        ));
      }
    }

    if (records.isEmpty && issues.isEmpty) {
      issues.add(const LocalSyncImportIssue(
        key: '',
        message: 'The export does not contain any Local Sync entries.',
      ));
    }

    return LocalSyncImportResult(records: records, issues: issues);
  }
}
