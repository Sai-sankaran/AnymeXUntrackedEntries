# Native Local Sync — architecture and implementation plan

Status: implementation in progress on `feat/native-local-sync`. The branch now contains the typed Local Sync sidecar model/store, MAL-Sync JSON-text parser and importer, library import preview, manual local-entry form, local status/progress editor, explicit manga/anime extension-link flow, reader progress integration, and `.anymex` backup/restore support. The default `main` branch is unchanged. These changes have been source-reviewed, but a Flutter/Dart build and device-level test have not yet been run in this environment.

## Objective

Reproduce the useful part of MAL-Sync Local Sync inside AnymeX:

- A title can be a first-class library entry without an AniList, MAL, or Simkl record.
- The user can keep personal status, chapter progress, score, tags/notes, and metadata locally.
- A local entry can optionally be connected to a manga/anime/novel item on an installed AnymeX extension.
- Reading progress remains owned by the local entry, not by the extension's identifier.
- A local entry can later be connected to a real online tracker entry without replacing its local identity or losing progress.
- The latest MAL-Sync JSON-text export can be imported as a migration source.

This feature is distinct from filesystem-backed local media and from library-wide chapter-update checking.

## Findings from the current fork

Repository: `Sai-sankaran/AnymeXUntrackedEntries`, baseline `main` at `d01cc4e9f1d6fb4a7740d83a25ab326c7c811e69`.

### Existing library storage is reusable

- `lib/database/isar_models/offline_media.dart` is the persistent library row. It already stores title variants, poster, description, media type, chapter list, current chapter and read chapters.
- `lib/controllers/offline/offline_storage_controller.dart` provides library streams, `addMediaToLibrary`, custom-list membership, and `addOrUpdateReadChapter`.
- `lib/screens/library/controller/library_controller.dart` reads all `OfflineMedia` rows by media type and supports custom lists. No parallel Local Sync library collection is needed.
- `OfflineMedia.toJson/fromJson` and `BackupRestoreService` already serialize normal library records.

### Three identity/meaning collisions must be avoided

1. `OfflineMedia.mediaId` becomes `Media.id` in `Media.fromOfflineMedia`. The details controller also uses `Media.id` when saving reading progress.
2. Extension detail calls use a source item's URL/ID: `source.methods.getDetail(DMedia.withUrl(mappedMedia.id))`. An app-owned synthetic ID is not a valid extension URL.
3. `LocalLibraryPaths.isLocalMediaId` recognises the `local::` prefix and routes details into filesystem chapter loading. Metadata-only Local Sync entries must not use that prefix.

There is a fourth semantic distinction: `OfflineMedia.status` is the title's publication status. It must not be overwritten with MAL-Sync's personal list status (Reading, Completed, On Hold, Dropped, Plan to Read).

### Existing extension and tracking behavior

- `Media` already has optional `sourceId` and `sourceName`.
- `Source` exposes a stable string `id`, `name`, `baseUrl`, `lang`, `repo`, and `managerId`; the exact selected source item is passed to `getDetail` as a URL.
- `SourceController` persists a preferred source by title ID, but that is only a source preference. It does not persist the exact source item selected for a local title.
- `MediaDetailsController._fetchContentFromSource` auto-maps ordinary catalogue media by title. Its direct-extension branch assumes `Media.id` is the extension item URL.
- `TrackBindingController` supports optional AniList/MAL/Simkl bindings. For extension media, reading should only push to an online tracker when an explicit binding exists. Local progress must not depend on that binding.
- `OfflineStorageController.addMedia` creates a placeholder chapter when adding a manga to a list. The Local Sync importer should not use that path blindly for a zero-progress record.

### Backup behavior

- `BackupRestoreService._buildBackupData` serializes `OfflineMedia` rows into `mangaLibrary`, `animeLibrary`, and `novelLibrary`.
- Companion key/value data is currently included under `kvEntries` only when `extensionsData` is selected.
- The `.anymex` import path supports merge and non-merge behavior. A Local Sync mapping is library data, not an extension preference, so it should not silently disappear when users exclude extension settings from a backup.

## Recommended data design

### 1. One canonical library identity

Use `OfflineMedia` as the canonical library row, with an app-owned ID such as:

```
untracked::manga::<stable-id>
untracked::anime::<stable-id>
untracked::novel::<stable-id>
```

The `untracked::` prefix is intentionally different from `local::`. Do not interpret it as a filesystem path.

The ID should be deterministic for imported MAL-Sync records (derived from the original Local Sync key) so re-importing the same export updates the existing entry rather than duplicating it. Manually created entries can use a generated stable ID.

Keep `mediaTypeIndex` correct and set `serviceIndex` to `ServicesType.extensions` for a metadata-only local record. Update `Media.fromOfflineMedia` to recognise the Local Sync origin and return an extension-capable media object without claiming it is filesystem media.

### 2. Companion Local Sync metadata in KeyValue

Avoid an Isar schema migration for the first version. Store one versioned JSON metadata record per local entry using the existing `DynamicKeys` / `KeyValue` mechanism.

Suggested record:

```json
{
  "schemaVersion": 1,
  "origin": "malSyncImport",
  "localStatus": "reading",
  "progress": 12,
  "volumeProgress": 0,
  "score": 0,
  "tags": "",
  "sourceHint": {
    "provider": "MangaFire",
    "url": "https://mangafire.to/title/example"
  },
  "extensionLink": {
    "sourceId": "installed-extension-id",
    "sourceName": "Selected source",
    "itemUrl": "https://source.example/manga/123",
    "linkedAt": "ISO-8601 timestamp"
  }
}
```

The names above describe the conceptual shape; implement typed Dart models and validation rather than passing unvalidated maps throughout the UI.

Important rules:
- `localStatus` is independent of `OfflineMedia.status`.
- `progress` is an integer count imported from MAL-Sync, not automatically proof that chapter number N exists.
- `sourceHint.url` is the original site URL from MAL-Sync's `sUrl`; it is not automatically an AnymeX extension item URL.
- `extensionLink.itemUrl` is the exact URL returned by an AnymeX extension search or selection.
- Never pass the local library ID to extension `getDetail`.
- A missing or stale `extensionLink` must not make the local record disappear.

### 3. Keep the two identity domains separate

| Purpose | Value |
|---|---|
| Local library / custom-list / progress key | `untracked::manga::<stable-id>` |
| Extension identity | `Source.id` |
| Extension item identity | Exact `DMedia.url` / returned `Media.id` |
| Optional online tracker identity | Existing `TrackBinding` remote ID |

When reading a linked item, AnymeX should use the stored `extensionLink.itemUrl` for `getDetail`, while all library writes and chapter progress continue to use the local library ID.

For the first release, support one active extension link per local entry. Keep the metadata format extensible so alternate/fallback links can be added later without a database redesign.

## Required user flows

### A. Create a local entry without a source

1. User enters a title and optional alternate title, cover, description, and type.
2. AnymeX creates the `OfflineMedia` row and Local Sync metadata.
3. The row appears in the ordinary library and can be added to a custom list.
4. The detail page remains usable for local metadata/status/progress even without an installed source.
5. The UI offers a clear “Link extension source” action; it does not fake a source ID or call `getDetail` with the local ID.

### B. Import MAL-Sync Local Sync export

The MAL-Sync export is JSON text even though the file extension is `.txt`. Its top-level keys follow:

```
local://<provider>/<anime|manga>/<provider-item-id>
```

Each record may contain `name`, `tags`, `sUrl`, `image`, `progress`, `volumeprogress`, `score`, and `status`.

Importer behavior:
- Parse and validate the entire file before writing anything.
- Recognise only the `anime`, `manga`, and supported `novel` types; unknown types should be reported, not guessed.
- Preserve original provider key, provider name, URL hint, cover, title, score, tags, progress, and status.
- Map MAL-Sync status codes 1/2/3/4/6 to local status values Reading/Completed/On Hold/Dropped/Plan to Read. Retain an explicit Unknown/No State case for 0 or unknown values.
- Keep source URL hints separate from extension links. Offer a linking step after import rather than assuming a provider key maps to an installed extension.
- Use deterministic local IDs so repeated import is idempotent.
- Detect conflicts and present a summary before commit. Do not silently overwrite higher local progress or edited metadata.
- Place imported records in a predictable library list (initial proposal: the existing Default list), with a separate option to choose another custom list.
- Anime entries remain anime. Do not coerce all imported entries to manga.

MAL-Sync Local Sync stores a progress count, not a full chapter read history. Do not fabricate a `readChapters` list of every integer chapter. Store the imported count in Local Sync metadata and add a proper progress display/override path. If history UI requires a current chapter marker, keep that marker clearly synthetic and reconcile it to an actual source chapter only after a source is linked.

### C. Link an extension

1. User opens a Local Sync entry and chooses “Link extension source”.
2. User selects an installed extension for the correct media type.
3. AnymeX searches that extension by title/alternate titles.
4. User explicitly selects the correct result.
5. Save `Source.id`, source display metadata, and the exact selected item URL in the companion metadata.
6. On subsequent opens, restore that source only if the same source ID is installed and supports the entry's media type.
7. Fetch chapter data using the saved item URL, but keep the local entry ID as the owner of progress.
8. If the extension is removed or the item URL stops working, retain the entry and progress and offer re-linking.

Do not treat `sUrl` from the MAL-Sync export as a valid extension item URL without validation. It is a legacy site URL/hint; the AnymeX extension may use a different host, route, or identifier.

### D. Optional online tracker binding

This is a later step. When the user chooses a real AniList/MAL/Simkl result, attach it through the existing `TrackBindingController`. Do not replace the local entry ID, create a second library row, or require a tracker account to continue reading locally.

## Implementation sequence

### Phase 0 — tests and migration contract
- Add unit tests for Local Sync metadata serialization, ID generation, MAL-Sync parsing, type mapping, and status mapping.
- Add importer preview/counts and validation errors before database writes.
- Define duplicate/re-import behavior and conflict policy.

### Phase 1 — local record foundation
- Add a Local Sync metadata model/store on top of `DynamicKeys`.
- Add a dedicated Local Sync creation/import service that creates `OfflineMedia` rows without the file-backed `local::` path.
- Add Local Sync origin detection and make service filtering keep Local Sync rows visible when unified library is disabled.
- Ensure rows appear in normal library and custom lists.
- Do not add source linking yet.

### Phase 2 — local status and progress
- Add Local Sync status/progress/score UI independent of online tracker controls.
- Keep local progress functional when there is no tracker binding and no source link.
- On actual chapter reads, update local progress from the selected chapter and preserve reader position.
- Do not synthesize chapter history from MAL-Sync's progress count.

### Phase 3 — MAL-Sync import
- Import the 143-entry export as a first-class AnymeX Local Sync library.
- Include anime and manga entries with metadata and original source URL hints.
- Implement preview, import summary, idempotent re-import, and backup/restore support.
- The source export is an input format, not a runtime dependency.

### Phase 4 — extension linking and chapter loading
- Add installed-source picker, source search, result confirmation, persistence, relink, and disconnect.
- Add the distinct source item URL to the details-fetch path while preserving local ID for progress writes.
- Add request-generation/stale-response safety using the existing controller pattern.
- Verify source removal and source updates do not delete the Local Sync row.

### Phase 5 — optional remote binding and update checks
- Allow explicit binding to a real AniList/MAL/Simkl entry.
- Consider a library-wide chapter update checker only after extension links are stable. It is separate from Local Sync and should not block this feature.

## Backup/restore contract

Local Sync data must survive normal `.anymex` backup/restore.

- Continue serializing its `OfflineMedia` row in the existing library arrays.
- Add an explicit top-level Local Sync metadata section (for example `localSyncRecords`) to backups, independent of the `extensionsData` selection.
- Restore it alongside its matching media rows; support merge and replace semantics.
- Ignore orphan metadata whose local media row was not imported, or report it for repair.
- Preserve existing custom-list membership and avoid duplicate IDs during merge.
- Test old backups with no Local Sync section; they must continue to restore unchanged.

## Acceptance tests

1. Create a local manga with no tracker and no source. It appears in the library after restart.
2. Read a real chapter from a linked extension. Progress is saved under the Local Sync ID, not the extension URL.
3. Close/reopen AnymeX. The same extension source and source item URL are restored, and chapter loading still works.
4. Remove the extension. The local title, progress, status, cover and notes remain; re-link is offered.
5. Switch the top-level service tab with unified library disabled. Local Sync entries remain visible.
6. Import the same MAL-Sync export twice. No duplicate entries are created and existing progress/edits are not silently downgraded.
7. Import an export containing both anime and manga. Types and chapter/episode paths remain correct.
8. Backup with `extensionsData: false`, restore, and verify Local Sync metadata and links still exist.
9. Restore with merge and with replace; existing non-Local-Sync records and custom lists follow the selected restore mode.
10. An unlinked Local Sync entry never sends its synthetic local ID to an extension's `getDetail`.
11. A Local Sync item with no remote binding never sends reading progress to AniList/MAL/Simkl.
12. File-backed `local::` records continue to load their filesystem chapters unchanged.

## Known risks / decisions to resolve during implementation

- The current details screen's empty-source state needs a Local Sync-specific “Link source” action; a generic no-source error is not enough.
- Current library history filtering relies on `currentChapter != null`; imported MAL-Sync progress is only a count. Add an explicit history/progress representation rather than inventing a fake list of read chapters.
- The library's title/service filters and details screen must both recognise Local Sync origin, without changing file-backed local media behavior.
- Local list status and title publication status are different fields and must remain separate.
- The converter's AniList matching result is not part of this import. Only records exported by MAL-Sync are imported as Local Sync; matched AniList entries continue through the normal AnymeX backup path.
- The source update checker is intentionally out of scope for the initial Local Sync feature.
