import 'package:anymex/models/local_sync/local_sync_record.dart';
import 'package:anymex/services/local_sync/local_sync_library_importer.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class LocalSyncCreatePage extends StatefulWidget {
  const LocalSyncCreatePage({super.key});

  @override
  State<LocalSyncCreatePage> createState() => _LocalSyncCreatePageState();
}

class _LocalSyncCreatePageState extends State<LocalSyncCreatePage> {
  final _titleController = TextEditingController();
  final _imageController = TextEditingController();
  final _tagsController = TextEditingController();
  final _progressController = TextEditingController(text: '0');
  final _scoreController = TextEditingController(text: '0');
  LocalSyncMediaType _mediaType = LocalSyncMediaType.manga;
  LocalSyncStatus _status = LocalSyncStatus.planToRead;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _imageController.dispose();
    _tagsController.dispose();
    _progressController.dispose();
    _scoreController.dispose();
    super.dispose();
  }

  String _statusLabel(LocalSyncStatus status) => switch (status) {
        LocalSyncStatus.unknown => 'Not Set',
        LocalSyncStatus.reading => 'Reading',
        LocalSyncStatus.completed => 'Completed',
        LocalSyncStatus.onHold => 'On Hold',
        LocalSyncStatus.dropped => 'Dropped',
        LocalSyncStatus.planToRead => 'Plan to Read',
      };

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a title.');
      return;
    }

    final progress = int.tryParse(_progressController.text.trim());
    final score = double.tryParse(_scoreController.text.trim());
    if (progress == null || progress < 0) {
      setState(() => _error = 'Progress must be a non-negative whole number.');
      return;
    }
    if (score == null || score < 0 || score > 10) {
      setState(() => _error = 'Score must be between 0 and 10.');
      return;
    }

    final imageUrl = _imageController.text.trim();
    if (imageUrl.isNotEmpty) {
      final uri = Uri.tryParse(imageUrl);
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        setState(() => _error = 'Cover URL must be a valid HTTP or HTTPS URL.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final type = _mediaType;
      final providerItemId =
          'manual-${DateTime.now().microsecondsSinceEpoch}';
      final record = LocalSyncRecord(
        originKey: 'local://AnymeX/${type.name}/$providerItemId',
        provider: 'AnymeX',
        providerItemId: providerItemId,
        mediaType: type,
        name: title,
        tags: _tagsController.text.trim(),
        imageUrl: imageUrl.isEmpty ? null : imageUrl,
        progress: progress,
        score: score,
        statusCode: LocalSyncRecord.statusCodeFor(_status),
      );

      final importer = LocalSyncLibraryImporter(
        storage: Get.find<OfflineStorageController>(),
      );
      await importer.createRecord(record);
      if (!mounted) return;
      snackBar('Local-only entry added to your library.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 19),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'Create local entry',
      headerSubtitle: 'No AniList, MAL, or extension result required',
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
            TextField(
              controller: _titleController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoration('Title', Icons.title_rounded),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<LocalSyncMediaType>(
              value: _mediaType,
              decoration: _decoration('Media type', Icons.category_outlined),
              items: LocalSyncMediaType.values
                  .map((type) => DropdownMenuItem(
                        value: type,
                        child: Text(type == LocalSyncMediaType.manga
                            ? 'Manga'
                            : 'Anime'),
                      ))
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _mediaType = value);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _imageController,
              keyboardType: TextInputType.url,
              decoration: _decoration('Cover image URL (optional)', Icons.image_outlined),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tagsController,
              decoration: _decoration('Tags / notes (optional)', Icons.sell_outlined),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<LocalSyncStatus>(
              value: _status,
              decoration: _decoration('Personal status', Icons.bookmark_outline),
              items: LocalSyncStatus.values
                  .map((status) => DropdownMenuItem(
                        value: status,
                        child: Text(_statusLabel(status)),
                      ))
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _status = value);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _progressController,
              keyboardType: TextInputType.number,
              decoration: _decoration(
                _mediaType == LocalSyncMediaType.manga
                    ? 'Chapters read'
                    : 'Episodes watched',
                Icons.format_list_numbered_rounded,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _scoreController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration('Score (0–10)', Icons.star_outline_rounded),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_rounded),
              label: Text(_saving ? 'Saving…' : 'Add to library'),
            ),
          ],
        ),
      ),
    );
  }
}
