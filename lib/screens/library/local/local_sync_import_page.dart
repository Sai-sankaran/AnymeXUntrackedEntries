import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/screens/library/local/local_sync_create_page.dart';
import 'package:anymex/services/local_sync/local_sync_import_parser.dart';
import 'package:anymex/services/local_sync/local_sync_library_importer.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class LocalSyncImportPage extends StatefulWidget {
  const LocalSyncImportPage({super.key});

  @override
  State<LocalSyncImportPage> createState() => _LocalSyncImportPageState();
}

class _LocalSyncImportPageState extends State<LocalSyncImportPage> {
  final _parser = const LocalSyncImportParser();
  final _fileName = ValueNotifier<String?>(null);
  LocalSyncImportResult? _preview;
  String? _fileContent;
  String? _error;
  bool _isPicking = false;
  bool _isImporting = false;
  LocalSyncLibraryImportSummary? _summary;

  @override
  void dispose() {
    _fileName.dispose();
    super.dispose();
  }

  Future<void> _pickExport() async {
    if (_isPicking || _isImporting) return;
    setState(() {
      _isPicking = true;
      _error = null;
      _summary = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'json'],
        allowMultiple: false,
        withData: true,
      );
      if (!mounted || result == null || result.files.isEmpty) return;

      final file = result.files.single;
      String content;
      if (file.bytes != null) {
        content = utf8.decode(file.bytes!, allowMalformed: false);
      } else if (file.path != null && file.path!.isNotEmpty) {
        content = await File(file.path!).readAsString();
      } else {
        throw const FormatException('The selected file could not be read.');
      }

      // Some text editors add a UTF-8 BOM. JSON exports remain valid after
      // stripping that leading marker.
      if (content.startsWith('\uFEFF')) {
        content = content.substring(1);
      }

      final preview = _parser.parse(content);
      if (!mounted) return;
      setState(() {
        _fileContent = content;
        _preview = preview;
        _fileName.value = file.name;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fileContent = null;
        _preview = null;
        _fileName.value = null;
        _error = e.toString();
      });
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _import() async {
    final content = _fileContent;
    final preview = _preview;
    if (content == null || preview == null || !preview.isValid || _isImporting) {
      return;
    }

    setState(() {
      _isImporting = true;
      _error = null;
    });

    try {
      final importer = LocalSyncLibraryImporter(
        storage: Get.find<OfflineStorageController>(),
      );
      final summary = await importer.importText(content);
      if (!mounted) return;
      setState(() {
        _summary = summary;
      });
      snackBar(
        'Imported ${summary.importedCount} Local Sync entries.',
        title: 'Local Sync import complete',
        icon: Icons.check_circle_outline,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Widget _metric(BuildContext context, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    )),
            const SizedBox(height: 3),
            Text(label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.62),
                    )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final isValid = preview?.isValid == true;
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'Import MAL-Sync Local Sync',
      headerSubtitle: 'Bring locally tracked titles into your AnymeX library',
      headerAction: IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.close_rounded),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select your MAL-Sync export',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Choose the .txt export from MAL-Sync Local Sync. It contains JSON data; AnymeX reads it directly and does not contact MAL or AniList.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _isPicking || _isImporting ? null : _pickExport,
                    icon: _isPicking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_open_outlined),
                    label: Text(_isPicking ? 'Reading file…' : 'Choose export file'),
                  ),
                  ValueListenableBuilder<String?>(
                    valueListenable: _fileName,
                    builder: (context, name, _) => name == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              name,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _isImporting
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LocalSyncCreatePage(),
                          ),
                        ),
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const Text('Create a local-only entry instead'),
              ),
            ),
            if (preview != null) ...[
              const SizedBox(height: 18),
              Text(
                'Import preview',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _metric(context, '${preview.records.length}', 'Valid entries'),
                  const SizedBox(width: 8),
                  _metric(context, '${preview.mangaCount}', 'Manga'),
                  const SizedBox(width: 8),
                  _metric(context, '${preview.animeCount}', 'Anime'),
                ],
              ),
              const SizedBox(height: 12),
              if (preview.issues.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer
                        .withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${preview.issues.length} issue(s) found. Import is blocked until the export is corrected.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...preview.issues.take(8).map((issue) => Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              issue.key.isEmpty
                                  ? issue.message
                                  : '${issue.key}\n${issue.message}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          )),
                      if (preview.issues.length > 8)
                        Text('…and ${preview.issues.length - 8} more'),
                    ],
                  ),
                ),
              if (preview.records.isNotEmpty) ...[
                Text(
                  'Examples',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                ...preview.records.take(5).map((record) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(record.mediaType.name == 'anime'
                          ? Icons.movie_outlined
                          : Icons.menu_book_outlined),
                      title: Text(record.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${record.provider} · ${record.progress} progress · ${record.localStatus.name}',
                      ),
                    )),
                if (preview.records.length > 5)
                  Text(
                    'And ${preview.records.length - 5} more entries',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'Existing local records are not overwritten on repeat import. Entries are added to the Default library list. Original MAL-Sync source URLs are saved as hints; they are not automatically treated as extension links.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.68),
                    ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_summary != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: Theme.of(context).colorScheme.primaryContainer
                      .withValues(alpha: 0.36),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Import complete',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text('${_summary!.importedCount} new entries added'),
                    Text('${_summary!.alreadyPresentCount} entries already existed'),
                    Text('${_summary!.sourceHintsCount} source URL hints retained'),
                    Text('${_summary!.animeCount} anime · ${_summary!.mangaCount} manga'),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: isValid && !_isImporting && _summary == null
                  ? _import
                  : null,
              icon: _isImporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_done_rounded),
              label: Text(_isImporting ? 'Importing…' : 'Import into library'),
            ),
          ],
        ),
      ),
    );
  }
}
