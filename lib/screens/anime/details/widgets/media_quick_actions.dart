import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/track/track_binding_controller.dart';
import 'package:anymex/screens/anime/details/controller/media_details_controller.dart';
import 'package:anymex/screens/anime/widgets/custom_list_dialog.dart';
import 'package:anymex/screens/anime/widgets/list_editor.dart';
import 'package:anymex/screens/downloads/widgets/track_sheet.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/models/local_sync/local_sync_record.dart';
import 'package:anymex/services/local_sync/local_sync_metadata_store.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/l10n/ui_labels.dart';
import 'package:anymex/l10n/l10n_extension.dart';

Widget buildMediaQuickActions(
  BuildContext context,
  MediaDetailsController controller, {
  EdgeInsetsGeometry? padding,
  double height = 42,
}) {
  return Padding(
    padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Obx(() {
      final currentMedia = controller.media.value;
      final isLocal = LocalLibraryPaths.isLocalMediaId(currentMedia.id);
      final isLocalSync = LocalSyncRecord.isLocalSyncMediaId(currentMedia.id);
      final isOnlineService =
          !isLocal && !isLocalSync &&
          currentMedia.serviceType != ServicesType.extensions;
      final isLoggedIn = isOnlineService &&
          currentMedia.serviceType.onlineService.isLoggedIn.value;
      final useTrackSheet = (!isOnlineService || controller.isLibraryEntry) &&
          Get.isRegistered<TrackBindingController>();

      return Row(
        children: [
          if (useTrackSheet) ...[
            Expanded(
              child: Obx(() {
                final trackCtrl = Get.find<TrackBindingController>();
                trackCtrl.bindingsVersion.value;
                final total = trackCtrl.loggedInTrackers().length;
                final bindingKey =
                    TrackBindingController.bindingKeyForMedia(currentMedia);
                final bound = trackCtrl.bindingCount(bindingKey);
                final isListed =
                    isOnlineService && controller.isListedMedia.value;
                final baseLabel = isListed &&
                        controller.mediaStatus.value.isNotEmpty
                    ? controller.mediaStatus.value
                    : context.l10n.track;
                final label =
                    total > 0 ? '$baseLabel ($bound/$total)' : baseLabel;

                return _buildQuickActionButton(
                  context: context,
                  icon: isListed
                      ? Icons.check_circle_rounded
                      : Icons.track_changes_rounded,
                  label: label,
                  isPrimary: bound > 0 || isListed,
                  radius: BorderRadius.circular(16),
                  height: height,
                  onTap: () => showTrackSheetForMedia(
                    context,
                    mediaId: bindingKey,
                    title: currentMedia.title,
                    poster: currentMedia.poster,
                    isManga: !controller.isAnime,
                    originMedia: isOnlineService ? currentMedia : null,
                  ),
                );
              }),
            ),
            const SizedBox(width: 8),
          ] else if (isLoggedIn) ...[
            Expanded(
              child: Obx(() {
                final isListed = controller.isListedMedia.value;
                final statusText = isListed
                    ? (controller.mediaStatus.value.isNotEmpty
                        ? controller.mediaStatus.value
                        : 'TRACKING')
                    : 'ADD TO LIST';

                return _buildQuickActionButton(
                  context: context,
                  radius: BorderRadius.circular(16),
                  icon:
                      isListed ? Icons.check_circle_rounded : Icons.add_rounded,
                  label: statusText,
                  isPrimary: true,
                  height: height,
                  onTap: () {
                    AnymeXSheet.custom(
                        ListEditorModal(
                          animeStatus: controller.mediaStatus,
                          animeScore: controller.mediaScore,
                          animeProgress: controller.mediaProgress,
                          currentAnime: controller.trackedMedia,
                          media: controller.media.value,
                          isManga: !controller.isAnime,
                          onUpdate: (id, score, status, progress, season,
                              startedAt, completedAt, isPrivate) {
                            controller.updateListEntry(
                              status: status,
                              progress: progress,
                              score: score,
                              season: season,
                              startedAt: startedAt,
                              completedAt: completedAt,
                              isPrivate: isPrivate,
                            );
                          },
                          onDelete: (id) {
                            controller.deleteListEntry();
                          },
                        ),
                        context);
                  },
                );
              }),
            ),
            const SizedBox(width: 8),
          ],
          if (isLocalSync) ...[
            Expanded(
              child: Obx(() {
                final status = controller.mediaStatus.value.isNotEmpty
                    ? controller.mediaStatus.value
                    : 'Set status';
                return _buildQuickActionButton(
                  context: context,
                  icon: Icons.bookmark_added_outlined,
                  label: status,
                  isPrimary: controller.mediaStatus.value.isNotEmpty,
                  radius: BorderRadius.circular(16),
                  height: height,
                  onTap: () => _showLocalSyncStatusEditor(context, controller),
                );
              }),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Obx(() {
              final inList = controller.isInCustomList.value;
              return _buildQuickActionButton(
                context: context,
                icon: inList
                    ? Icons.bookmark_added_rounded
                    : Icons.bookmark_add_outlined,
                label: uiLabel(context.l10n, inList ? 'In Custom List' : 'Custom List'),
                isPrimary: inList,
                radius: BorderRadius.circular(16),
                height: height,
                onTap: () async {
                  await showDialog(
                    context: context,
                    builder: (context) => CustomListDialog(
                      original: controller.media.value,
                    ),
                  );
                  controller.checkIfInCustomList();
                },
              );
            }),
          ),
        ],
      );
    }),
  );
}

Widget _buildQuickActionButton({
  required BuildContext context,
  required IconData icon,
  required String label,
  required VoidCallback onTap,
  required BorderRadius radius,
  bool isPrimary = false,
  double height = 42,
}) {
  final colors = context.colors;
  final borderClr = isPrimary
      ? colors.primary.opaque(0.25, iReallyMeanIt: true)
      : colors.onSurface.opaque(0.08, iReallyMeanIt: true);
  final bgClr = isPrimary
      ? colors.primary.opaque(0.12, iReallyMeanIt: true)
      : colors.surfaceContainerHighest.opaque(0.35, iReallyMeanIt: true);
  final textClr = isPrimary ? colors.primary : colors.onSurface;

  return Material(
    color: bgClr,
    borderRadius: radius,
    child: InkWell(
      borderRadius: radius,
      onTap: onTap,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: borderClr, width: 1.0),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: textClr,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: AnymeXText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textClr,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showLocalSyncStatusEditor(
  BuildContext context,
  MediaDetailsController controller,
) async {
  final record =
      const LocalSyncMetadataStore().readSafe(controller.media.value.id);
  if (record == null) {
    snackBar('Local Sync metadata is unavailable for this entry.');
    return;
  }

  var selectedStatus = record.localStatus;
  final progressController =
      TextEditingController(text: record.progress.toString());
  final scoreController =
      TextEditingController(text: record.score.toStringAsFixed(1));

  String statusLabel(LocalSyncStatus status) => switch (status) {
        LocalSyncStatus.unknown => 'Not Set',
        LocalSyncStatus.reading =>
            record.mediaType == LocalSyncMediaType.anime ? 'Watching' : 'Reading',
        LocalSyncStatus.completed => 'Completed',
        LocalSyncStatus.onHold => 'On Hold',
        LocalSyncStatus.dropped => 'Dropped',
        LocalSyncStatus.planToRead => 'Plan to Read',
      };

  try {
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Local Sync status'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<LocalSyncStatus>(
                  value: selectedStatus,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: LocalSyncStatus.values
                      .map((status) => DropdownMenuItem(
                            value: status,
                            child: Text(statusLabel(status)),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedStatus = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: progressController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Chapter / episode progress',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: scoreController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Score (0–10)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (shouldSave != true) return;

    final progress = int.tryParse(progressController.text.trim());
    final score = double.tryParse(scoreController.text.trim());
    if (progress == null || progress < 0 || score == null || score < 0 || score > 10) {
      snackBar('Enter a non-negative progress count and a score from 0 to 10.');
      return;
    }

    final saved = await controller.updateLocalSyncState(
      status: selectedStatus,
      progress: progress,
      score: score,
    );
    if (saved) snackBar('Local Sync status updated.');
  } finally {
    progressController.dispose();
    scoreController.dispose();
  }
}
