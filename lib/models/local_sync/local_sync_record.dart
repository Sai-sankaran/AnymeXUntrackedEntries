import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Media categories supported by MAL-Sync Local Sync export keys.
enum LocalSyncMediaType {
  anime,
  manga,
}

/// Personal list state from MAL-Sync. This is deliberately separate from
/// OfflineMedia.status, which describes the title's publication status.
enum LocalSyncStatus {
  unknown,
  reading,
  completed,
  onHold,
  dropped,
  planToRead,
}

class LocalSyncRecord {
  static const int currentSchemaVersion = 1;
  static const String localMediaIdPrefix = 'untracked::';

  static bool isLocalSyncMediaId(String? mediaId) =>
      mediaId != null && mediaId.startsWith(localMediaIdPrefix);

  final int schemaVersion;
  final String originKey;
  final String provider;
  final String providerItemId;
  final LocalSyncMediaType mediaType;
  final String name;
  final String tags;
  final String? sourceUrl;
  final String? imageUrl;
  final int progress;
  final int volumeProgress;
  final double score;
  final int statusCode;

  /// Exact AnymeX extension ID, when the user has linked this entry.
  final String? extensionSourceId;
  final String? extensionSourceName;

  /// Exact item URL returned by the selected AnymeX extension.
  /// Never substitute [originKey] or the generated local library ID here.
  final String? extensionItemUrl;
  final String? extensionLinkedAt;

  const LocalSyncRecord({
    this.schemaVersion = currentSchemaVersion,
    required this.originKey,
    required this.provider,
    required this.providerItemId,
    required this.mediaType,
    required this.name,
    this.tags = '',
    this.sourceUrl,
    this.imageUrl,
    this.progress = 0,
    this.volumeProgress = 0,
    this.score = 0,
    this.statusCode = 0,
    this.extensionSourceId,
    this.extensionSourceName,
    this.extensionItemUrl,
    this.extensionLinkedAt,
  });

  /// Stable app-owned ID for the library row. The original MAL-Sync key is
  /// hashed so that importing the same export again addresses the same row.
  String get localMediaId {
    final digest = sha256.convert(utf8.encode(originKey)).toString();
    return 'untracked::${mediaType.name}::${digest.substring(0, 32)}';
  }

  LocalSyncStatus get localStatus => switch (statusCode) {
        1 => LocalSyncStatus.reading,
        2 => LocalSyncStatus.completed,
        3 => LocalSyncStatus.onHold,
        4 => LocalSyncStatus.dropped,
        6 || 24 => LocalSyncStatus.planToRead,
        23 => LocalSyncStatus.reading,
        _ => LocalSyncStatus.unknown,
      };

  String get statusLabel => switch (localStatus) {
        LocalSyncStatus.reading =>
          mediaType == LocalSyncMediaType.anime ? 'Watching' : 'Reading',
        LocalSyncStatus.completed => 'Completed',
        LocalSyncStatus.onHold => 'On Hold',
        LocalSyncStatus.dropped => 'Dropped',
        LocalSyncStatus.planToRead => 'Plan to Read',
        LocalSyncStatus.unknown => 'Not Set',
      };

  static int statusCodeFor(LocalSyncStatus status) => switch (status) {
        LocalSyncStatus.unknown => 0,
        LocalSyncStatus.reading => 1,
        LocalSyncStatus.completed => 2,
        LocalSyncStatus.onHold => 3,
        LocalSyncStatus.dropped => 4,
        LocalSyncStatus.planToRead => 6,
      };

  bool get hasExtensionLink =>
      (extensionSourceId?.isNotEmpty ?? false) &&
      (extensionItemUrl?.isNotEmpty ?? false);

  factory LocalSyncRecord.fromMalSyncEntry(
    String originKey,
    Map<String, dynamic> value,
  ) {
    final uri = Uri.tryParse(originKey);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'local' ||
        !originKey.toLowerCase().startsWith('local://')) {
      throw FormatException('Expected a MAL-Sync local:// key.', originKey);
    }

    final segments = uri.pathSegments;
    if (segments.length < 2) {
      throw FormatException(
        'Expected local://<provider>/<anime|manga>/<id>.',
        originKey,
      );
    }

    final typeText = segments[0].toLowerCase();
    final LocalSyncMediaType mediaType;
    switch (typeText) {
      case 'anime':
        mediaType = LocalSyncMediaType.anime;
        break;
      case 'manga':
        mediaType = LocalSyncMediaType.manga;
        break;
      default:
        throw FormatException(
          'Unsupported MAL-Sync media type: $typeText.',
          originKey,
        );
    }

    final schemeSeparator = originKey.indexOf('://');
    final authorityStart = schemeSeparator + 3;
    final authorityEnd = originKey.indexOf('/', authorityStart);
    final rawAuthority = authorityEnd == -1
        ? originKey.substring(authorityStart)
        : originKey.substring(authorityStart, authorityEnd);
    final provider = Uri.decodeComponent(rawAuthority.trim());
    if (provider.isEmpty || provider.contains('@')) {
      throw FormatException('Missing or invalid provider in MAL-Sync key.', originKey);
    }

    final providerItemId = segments[1].trim();
    if (providerItemId.isEmpty) {
      throw FormatException('Missing provider item ID.', originKey);
    }

    final name = _readString(value['name'], fallback: 'Unknown');
    final tags = _readString(value['tags']);
    final sourceUrl = _readOptionalString(value['sUrl']);
    final imageUrl = _readOptionalString(value['image']);

    return LocalSyncRecord(
      originKey: originKey,
      provider: provider,
      providerItemId: providerItemId,
      mediaType: mediaType,
      name: name,
      tags: tags,
      sourceUrl: sourceUrl,
      imageUrl: imageUrl,
      progress: _readInt(value['progress']),
      volumeProgress: _readInt(value['volumeprogress']),
      score: _readDouble(value['score']),
      statusCode: _readInt(value['status']),
    );
  }

  factory LocalSyncRecord.fromJson(Map<String, dynamic> json) {
    final version = _readInt(json['schemaVersion'], fallback: 0);
    if (version != currentSchemaVersion) {
      throw FormatException('Unsupported Local Sync metadata version: $version.');
    }

    final mediaTypeText = _readString(json['mediaType']).toLowerCase();
    final LocalSyncMediaType mediaType;
    switch (mediaTypeText) {
      case 'anime':
        mediaType = LocalSyncMediaType.anime;
        break;
      case 'manga':
        mediaType = LocalSyncMediaType.manga;
        break;
      default:
        throw FormatException('Invalid Local Sync media type: $mediaTypeText.');
    }

    return LocalSyncRecord(
      schemaVersion: version,
      originKey: _readString(json['originKey']),
      provider: _readString(json['provider']),
      providerItemId: _readString(json['providerItemId']),
      mediaType: mediaType,
      name: _readString(json['name'], fallback: 'Unknown'),
      tags: _readString(json['tags']),
      sourceUrl: _readOptionalString(json['sourceUrl']),
      imageUrl: _readOptionalString(json['imageUrl']),
      progress: _readInt(json['progress']),
      volumeProgress: _readInt(json['volumeProgress']),
      score: _readDouble(json['score']),
      statusCode: _readInt(json['statusCode']),
      extensionSourceId: _readOptionalString(json['extensionSourceId']),
      extensionSourceName: _readOptionalString(json['extensionSourceName']),
      extensionItemUrl: _readOptionalString(json['extensionItemUrl']),
      extensionLinkedAt: _readOptionalString(json['extensionLinkedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'originKey': originKey,
        'provider': provider,
        'providerItemId': providerItemId,
        'mediaType': mediaType.name,
        'name': name,
        'tags': tags,
        'sourceUrl': sourceUrl,
        'imageUrl': imageUrl,
        'progress': progress,
        'volumeProgress': volumeProgress,
        'score': score,
        'statusCode': statusCode,
        'extensionSourceId': extensionSourceId,
        'extensionSourceName': extensionSourceName,
        'extensionItemUrl': extensionItemUrl,
        'extensionLinkedAt': extensionLinkedAt,
      };

  LocalSyncRecord copyWith({
    String? extensionSourceId,
    String? extensionSourceName,
    String? extensionItemUrl,
    String? extensionLinkedAt,
    bool clearExtensionLink = false,
    int? progress,
    int? volumeProgress,
    double? score,
    int? statusCode,
    String? tags,
    String? name,
    String? imageUrl,
    String? sourceUrl,
  }) {
    return LocalSyncRecord(
      schemaVersion: schemaVersion,
      originKey: originKey,
      provider: provider,
      providerItemId: providerItemId,
      mediaType: mediaType,
      name: name ?? this.name,
      tags: tags ?? this.tags,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      imageUrl: imageUrl ?? this.imageUrl,
      progress: progress ?? this.progress,
      volumeProgress: volumeProgress ?? this.volumeProgress,
      score: score ?? this.score,
      statusCode: statusCode ?? this.statusCode,
      extensionSourceId:
          clearExtensionLink ? null : extensionSourceId ?? this.extensionSourceId,
      extensionSourceName:
          clearExtensionLink ? null : extensionSourceName ?? this.extensionSourceName,
      extensionItemUrl:
          clearExtensionLink ? null : extensionItemUrl ?? this.extensionItemUrl,
      extensionLinkedAt:
          clearExtensionLink ? null : extensionLinkedAt ?? this.extensionLinkedAt,
    );
  }

  static String _readString(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    final result = value.toString().trim();
    return result.isEmpty ? fallback : result;
  }

  static String? _readOptionalString(dynamic value) {
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }

  static int _readInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is num) {
      final result = value.toInt();
      return result < 0 ? 0 : result;
    }
    final parsed = int.tryParse(value?.toString().trim() ?? '');
    if (parsed == null) return fallback;
    return parsed < 0 ? 0 : parsed;
  }

  static double _readDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().trim() ?? '') ?? 0;
  }
}
