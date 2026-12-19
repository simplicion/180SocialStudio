import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/native_engine/device_media_handoff_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/vault_item.dart';
import '../dashboard/studio_dashboard_screen.dart';
import '../projects/project_provider.dart';
import '../studio/teleprompter_setup_sheet.dart';
import 'vault_action_sheet.dart';
import 'vault_provider.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  void _openFolderInStudio(BuildContext context, WidgetRef ref, VaultFolder folder) {
    final allItems = ref.read(vaultItemsProvider).valueOrNull ?? [];
    final folderItems = allItems.where((i) => i.folderId == folder.id).toList();

    final videoClips = folderItems.where((i) => i.type == VaultItemType.video).toList();
    final scriptNotes = folderItems.where((i) => i.type == VaultItemType.note).toList();

    final script = scriptNotes.isNotEmpty ? scriptNotes.first.noteContent : null;
    final hook = scriptNotes.isNotEmpty ? scriptNotes.first.name : null;
    final activeProjectId = ref.read(activeProjectProvider).valueOrNull?.id;

    if (videoClips.isEmpty) {
      showTeleprompterSetupSheet(
        context,
        projectId: activeProjectId,
        initialFolder: folder,
        prefillHook: hook,
        prefillScript: script,
      );
      return;
    }

    // Clips synced from another phone have no file here; only local takes can be edited.
    if (!videoClips.any((c) => c.localPath?.isNotEmpty ?? false)) {
      showError(context, 'These clips were recorded on another device. Open this folder on that phone to edit them.');
      return;
    }

    // Studio loads every clip of the folder, in take order (folderId), not just the first one.
    context.push(
      '/studio/session${activeProjectId != null ? '?projectId=$activeProjectId' : ''}',
      extra: {
        'hook': hook,
        'script': script,
        'folderId': folder.id,
        'folderName': folder.name,
      },
    );
  }

  void _shootWithFolderTeleprompter(BuildContext context, WidgetRef ref, VaultFolder folder) {
    final activeProjectId = ref.read(activeProjectProvider).valueOrNull?.id;
    final allItems = ref.read(vaultItemsProvider).valueOrNull ?? [];
    final folderItems = allItems.where((i) => i.folderId == folder.id).toList();
    final scriptNotes = folderItems.where((i) => i.type == VaultItemType.note).toList();
    final script = scriptNotes.isNotEmpty ? scriptNotes.first.noteContent : null;
    final hook = scriptNotes.isNotEmpty ? scriptNotes.first.name : null;

    showTeleprompterSetupSheet(
      context,
      projectId: activeProjectId,
      initialFolder: folder,
      prefillHook: hook,
      prefillScript: script,
    );
  }

  void _openItemInStudio(BuildContext context, WidgetRef ref, VaultItem item) {
    final activeProjectId = ref.read(activeProjectProvider).valueOrNull?.id;

    if (item.type == VaultItemType.video || item.type == VaultItemType.image) {
      context.push(
        '/studio/session${activeProjectId != null ? '?projectId=$activeProjectId' : ''}',
        extra: {
          'sourcePath': item.localPath,
          'hook': item.name,
        },
      );
    } else if (item.type == VaultItemType.note) {
      context.push(
        '/studio/session${activeProjectId != null ? '?projectId=$activeProjectId' : ''}',
        extra: {
          'hook': item.name,
          'script': item.noteContent,
        },
      );
    }
  }

  void _shootWithTeleprompter(BuildContext context, WidgetRef ref, VaultItem item) {
    final activeProjectId = ref.read(activeProjectProvider).valueOrNull?.id;
    final allFolders = ref.read(vaultFoldersProvider).valueOrNull ?? [];
    final currentFolder = item.folderId != null
        ? allFolders.where((f) => f.id == item.folderId).firstOrNull
        : null;

    showTeleprompterSetupSheet(
      context,
      projectId: activeProjectId,
      initialFolder: currentFolder,
      prefillHook: item.name,
      prefillScript: item.noteContent,
    );
  }

  Future<void> _showMoveDialog(BuildContext context, WidgetRef ref, VaultItem item) async {
    final folders = ref.read(vaultFoldersProvider).valueOrNull ?? [];
    final selectedFolderId = await AppBottomSheet.show<String?>(
      context: context,
      title: 'Move to Folder',
      subtitle: 'Select destination for "${item.name}"',
      icon: Icon(Icons.drive_file_move_rounded, color: AppTheme.primary, size: 22),
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: AppTheme.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
      ],
      builder: (ctx) => Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            leading: const Icon(Icons.folder_off_rounded, color: Colors.white70),
            title: const Text('Vault Root (No folder)'),
            selected: item.folderId == null,
            selectedTileColor: AppTheme.primary.withValues(alpha: 0.15),
            onTap: () => Navigator.pop(ctx, ''),
          ),
          const Divider(),
          ...folders.map(
            (f) => ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
              leading: Icon(Icons.folder_rounded, color: AppTheme.textPrimary),
              title: Text(f.name),
              selected: item.folderId == f.id,
              selectedTileColor: AppTheme.primary.withValues(alpha: 0.15),
              onTap: () => Navigator.pop(ctx, f.id),
            ),
          ),
        ],
        ),
      ),
    );

    if (selectedFolderId != null && context.mounted) {
      final newFolderId = selectedFolderId.isEmpty ? null : selectedFolderId;
      await ref.read(vaultItemsProvider.notifier).moveItem(item.id, newFolderId);
      if (context.mounted) showSuccess(context, 'Moved "${item.name}"');
    }
  }

  void _showNoteModal(BuildContext context, WidgetRef ref, VaultItem item) {
    showModalBottomSheet(
      context: context,
    useRootNavigator: true,
      backgroundColor: AppTheme.surfaceElevated,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scroll) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: ListView(
            controller: scroll,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: item.noteCategory.color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.noteCategory.label.toUpperCase(),
                      style: TextStyle(
                        color: item.noteCategory.color,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Edit Note',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () {
                      Navigator.pop(ctx);
                      showCreateNoteDialog(context, ref, existing: item);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  item.noteContent ?? '(Empty note)',
                  style: const TextStyle(fontSize: 14, height: 1.5, color: Colors.white),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy Text'),
                      onPressed: () async {
                        if (item.noteContent != null && item.noteContent!.isNotEmpty) {
                          await Clipboard.setData(ClipboardData(text: item.noteContent!));
                          if (context.mounted) {
                            showSuccess(context, 'Copied note content to clipboard');
                          }
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: const Text('Teleprompter'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _shootWithTeleprompter(context, ref, item);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.movie_creation_rounded, size: 18),
                label: const Text('Open & Sequence in Video Studio'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _openItemInStudio(context, ref, item);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFolderActionsSheet(BuildContext context, WidgetRef ref, VaultFolder folder) async {
    await AppBottomSheet.show<void>(
      context: context,
      title: folder.name,
      icon: Icon(Icons.folder_rounded, color: AppTheme.textPrimary, size: 22),
      builder: (ctx) => Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.movie_creation_rounded, color: AppTheme.success),
            title: const Text('Edit in Studio'),
            onTap: () {
              Navigator.pop(ctx);
              _openFolderInStudio(context, ref, folder);
            },
          ),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.videocam_rounded, color: AppTheme.primary),
            title: const Text('Shoot with Teleprompter'),
            onTap: () {
              Navigator.pop(ctx);
              _shootWithFolderTeleprompter(context, ref, folder);
            },
          ),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.note_add_rounded, color: AppTheme.accent),
            title: const Text('Add Note'),
            onTap: () {
              Navigator.pop(ctx);
              ref.read(activeFolderIdProvider.notifier).state = folder.id;
              showCreateNoteDialog(context, ref);
            },
          ),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.edit_rounded, color: AppTheme.textPrimary),
            title: const Text('Rename Folder'),
            onTap: () {
              Navigator.pop(ctx);
              showCreateFolderDialog(context, ref, existing: folder);
            },
          ),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.delete_outline_rounded, color: AppTheme.error),
            title: Text('Delete Folder', style: TextStyle(color: AppTheme.error)),
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await confirm(
                context,
                title: 'Delete folder "${folder.name}"?',
                message: 'This removes the folder and keeps its files in Library.',
                action: 'Delete',
                destructive: true,
              );
              if (ok && context.mounted) {
                await ref.read(vaultFoldersProvider.notifier).deleteFolder(folder.id);
                if (context.mounted) showSuccess(context, 'Folder deleted');
              }
            },
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _showFileActionsSheet(BuildContext context, WidgetRef ref, VaultItem item) async {
    final isNote = item.type == VaultItemType.note;
    final isVideo = item.type == VaultItemType.video;

    await AppBottomSheet.show<void>(
      context: context,
      title: item.name,
      icon: Icon(
        isNote
            ? Icons.edit_note_rounded
            : isVideo
                ? Icons.videocam_rounded
                : Icons.insert_drive_file_rounded,
        color: AppTheme.textPrimary,
        size: 22,
      ),
      builder: (ctx) => Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          if (isNote && (item.noteContent?.isNotEmpty ?? false))
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.copy_rounded, color: AppTheme.textPrimary),
              title: const Text('Copy Script / Note'),
              onTap: () async {
                Navigator.pop(ctx);
                await Clipboard.setData(ClipboardData(text: item.noteContent!));
                if (context.mounted) showSuccess(context, 'Copied to clipboard');
              },
            ),
          if (isNote)
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.visibility_rounded, color: AppTheme.primary),
              title: const Text('View / Edit Note'),
              onTap: () {
                Navigator.pop(ctx);
                _showNoteModal(context, ref, item);
              },
            ),
          if (isVideo || isNote)
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.movie_creation_rounded, color: AppTheme.success),
              title: const Text('Edit in Studio'),
              onTap: () {
                Navigator.pop(ctx);
                _openItemInStudio(context, ref, item);
              },
            ),
          if (isNote)
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.videocam_rounded, color: AppTheme.primary),
              title: const Text('Shoot with Teleprompter'),
              onTap: () {
                Navigator.pop(ctx);
                _shootWithTeleprompter(context, ref, item);
              },
            ),
          if (isVideo && (item.localPath?.isNotEmpty ?? false)) ...[
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.video_settings_rounded, color: AppTheme.accent),
              title: const Text('Open in Instagram Edits'),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await DeviceMediaHandoffService.openVideoInExternalApp(
                    item.localPath!,
                    preferInstagramEdits: true,
                    title: item.name,
                  );
                } catch (e) {
                  if (context.mounted) showError(context, '$e');
                }
              },
            ),
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              leading: Icon(Icons.ios_share_rounded, color: AppTheme.textPrimary),
              title: const Text('Share / Open in Other App'),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await DeviceMediaHandoffService.openVideoInExternalApp(
                    item.localPath!,
                    preferInstagramEdits: false,
                    title: item.name,
                  );
                } catch (e) {
                  if (context.mounted) showError(context, '$e');
                }
              },
            ),
          ],
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.drive_file_move_rounded, color: AppTheme.textPrimary),
            title: const Text('Move to Another Folder'),
            onTap: () {
              Navigator.pop(ctx);
              _showMoveDialog(context, ref, item);
            },
          ),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
            leading: Icon(Icons.delete_outline_rounded, color: AppTheme.error),
            title: Text('Delete', style: TextStyle(color: AppTheme.error)),
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await confirm(
                context,
                title: 'Delete "${item.name}"?',
                message: 'This removes the item from your Library.',
                action: 'Delete',
                destructive: true,
              );
              if (ok && context.mounted) {
                await ref.read(vaultItemsProvider.notifier).deleteItem(item.id);
                if (context.mounted) showSuccess(context, 'Deleted');
              }
            },
          ),
        ],
      ),
      ),
    );
  }

  void _openFolderFullScreen(BuildContext context, WidgetRef ref, VaultFolder folder) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => _FullScreenFolderView(
          folderId: folder.id,
          onOpenItem: (item) {
            if (item.type == VaultItemType.note) {
              _showNoteModal(context, ref, item);
            } else {
              _showFileActionsSheet(context, ref, item);
            }
          },
          onHoldItem: (item) => _showFileActionsSheet(context, ref, item),
          onShootFolder: (f) => _shootWithFolderTeleprompter(context, ref, f),
          onOpenFolderInStudio: (f) => _openFolderInStudio(context, ref, f),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeFolderId = ref.watch(activeFolderIdProvider);
    final folders = ref.watch(currentViewFoldersProvider);
    final items = ref.watch(filteredVaultItemsProvider);
    final allItems = ref.watch(vaultItemsProvider).valueOrNull ?? [];
    final search = ref.watch(vaultSearchQueryProvider);
    final activeFilter = ref.watch(vaultTypeFilterProvider);
    final gridCols = MediaQuery.of(context).size.width >= 700 ? 5 : 4;

    return Scaffold(
      appBar: workspaceAppBar(context, ref),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'library.vault.fab',
        icon: const Icon(Icons.add_rounded, size: 22),
        label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: AppTheme.primary,
        onPressed: () => showVaultActionSheet(context, ref),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(vaultFoldersProvider);
          ref.invalidate(vaultItemsProvider);
        },
        child: CustomScrollView(
          slivers: [
            // ── Search & Filter Header ──
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (v) => ref.read(vaultSearchQueryProvider.notifier).state = v,
                      decoration: InputDecoration(
                        hintText: 'Search clips, folders, scripts...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: search.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () => ref.read(vaultSearchQueryProvider.notifier).state = '',
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor: AppTheme.surfaceElevated,
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide: BorderSide(color: AppTheme.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide: BorderSide(color: AppTheme.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                          borderSide: BorderSide(color: AppTheme.primary),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterChip(
                            label: 'All',
                            icon: Icons.dashboard_rounded,
                            selected: activeFilter == 'all',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'all',
                          ),
                          _FilterChip(
                            label: 'Folders',
                            icon: Icons.folder_rounded,
                            selected: activeFilter == 'folder',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'folder',
                          ),
                          _FilterChip(
                            label: 'Videos',
                            icon: Icons.videocam_rounded,
                            selected: activeFilter == 'video',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'video',
                          ),
                          _FilterChip(
                            label: 'Scripts',
                            icon: Icons.edit_note_rounded,
                            selected: activeFilter == 'note',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'note',
                          ),
                          _FilterChip(
                            label: 'Photos',
                            icon: Icons.image_rounded,
                            selected: activeFilter == 'image',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'image',
                          ),
                          _FilterChip(
                            label: 'Docs',
                            icon: Icons.description_rounded,
                            selected: activeFilter == 'document',
                            onTap: () => ref.read(vaultTypeFilterProvider.notifier).state = 'document',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Compact Monochrome 4+ Column Folders Grid ──
            if (folders.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 4),
                  child: AppSectionTitleBar(
                    title: 'Folders',
                    infoTopicId: 'library_workspace',
                    trailing: Text(
                      '${folders.length}',
                      style: AppTextStyles.caption(AppTheme.textMuted),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 6),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: gridCols,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.9,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) {
                      final folder = folders[i];
                      final folderItemCount = allItems.where((it) => it.folderId == folder.id).length;

                      return _FolderCard(
                        folder: folder,
                        itemCount: folderItemCount,
                        onTap: () => _openFolderFullScreen(context, ref, folder),
                        onLongPress: () => _showFolderActionsSheet(context, ref, folder),
                      );
                    },
                    childCount: folders.length,
                  ),
                ),
              ),
            ],

            // ── Loose Files Section ──
            if (items.isNotEmpty || folders.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 4),
                  child: AppSectionTitleBar(
                    title: 'Files & Scripts',
                    trailing: Text(
                      '${items.length}',
                      style: AppTextStyles.caption(AppTheme.textMuted),
                    ),
                  ),
                ),
              ),

            if (items.isEmpty && folders.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyView(
                  icon: Icons.video_collection_rounded,
                  title: search.isNotEmpty ? 'No matching items' : 'Library is empty',
                  message: search.isNotEmpty
                      ? 'Try different keywords.'
                      : 'Add clips, scripts, or folders to begin.',
                  actionLabel: 'Add',
                  onAction: () => showVaultActionSheet(context, ref),
                ),
              )
            else if (items.isEmpty && activeFolderId != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'No files here yet.',
                      style: AppTextStyles.caption(AppTheme.textSecondary),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, AppSpacing.md, 96),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) {
                      final item = items[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _VaultItemTile(
                          item: item,
                          onTap: () => _showFileActionsSheet(context, ref, item),
                          onLongPress: () => _showFileActionsSheet(context, ref, item),
                          onOpenInStudio: () => _openItemInStudio(context, ref, item),
                          onTeleprompter: item.type == VaultItemType.note
                              ? () => _shootWithTeleprompter(context, ref, item)
                              : null,
                          onOpenExternal: item.type == VaultItemType.video && (item.localPath?.isNotEmpty ?? false)
                              ? () => DeviceMediaHandoffService.openVideoInExternalApp(
                                    item.localPath!,
                                    preferInstagramEdits: true,
                                    title: item.name,
                                  )
                              : null,
                          onMove: () => _showMoveDialog(context, ref, item),
                          onEdit: item.type == VaultItemType.note
                              ? () => showCreateNoteDialog(context, ref, existing: item)
                              : null,
                          onDelete: () async {
                            final ok = await confirm(
                              context,
                              title: 'Delete "${item.name}"?',
                              message: 'This removes the item from your Library.',
                              action: 'Delete',
                              destructive: true,
                            );
                            if (ok && context.mounted) {
                              await ref.read(vaultItemsProvider.notifier).deleteItem(item.id);
                              if (context.mounted) showSuccess(context, 'Deleted');
                            }
                          },
                        ),
                      );
                    },
                    childCount: items.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen folder browser hiding shell chrome & bottom navigation.
class _FullScreenFolderView extends ConsumerWidget {
  const _FullScreenFolderView({
    required this.folderId,
    required this.onOpenItem,
    required this.onHoldItem,
    required this.onShootFolder,
    required this.onOpenFolderInStudio,
  });

  final String folderId;
  final void Function(VaultItem item) onOpenItem;
  final void Function(VaultItem item) onHoldItem;
  final void Function(VaultFolder folder) onShootFolder;
  final void Function(VaultFolder folder) onOpenFolderInStudio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allFolders = ref.watch(vaultFoldersProvider).valueOrNull ?? [];
    final folder = allFolders.where((f) => f.id == folderId).firstOrNull;
    final allItems = ref.watch(vaultItemsProvider).valueOrNull ?? [];
    final items = allItems.where((i) => i.folderId == folderId).toList();

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(
          folder?.name ?? 'Folder',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (folder != null) ...[
            IconButton(
              tooltip: 'Shoot with Teleprompter',
              icon: Icon(Icons.videocam_rounded, color: AppTheme.primary),
              onPressed: () => onShootFolder(folder),
            ),
            IconButton(
              tooltip: 'Edit in Studio',
              icon: Icon(Icons.movie_creation_rounded, color: AppTheme.success),
              onPressed: () => onOpenFolderInStudio(folder),
            ),
          ],
        ],
      ),
      body: items.isEmpty
          ? Center(
              child: EmptyView(
                icon: Icons.folder_open_rounded,
                title: 'Folder is empty',
                message: 'Shoot takes or add notes into this folder.',
                actionLabel: folder != null ? 'Shoot with Teleprompter' : null,
                onAction: folder != null ? () => onShootFolder(folder) : null,
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xxl),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final item = items[i];
                final isNote = item.type == VaultItemType.note;
                final isVideo = item.type == VaultItemType.video;
                return _VaultItemTile(
                  item: item,
                  onTap: () => onOpenItem(item),
                  onLongPress: () => onHoldItem(item),
                  onOpenInStudio: () => onHoldItem(item),
                  onTeleprompter: isNote ? () => onHoldItem(item) : null,
                  onOpenExternal: isVideo && (item.localPath?.isNotEmpty ?? false)
                      ? () => DeviceMediaHandoffService.openVideoInExternalApp(
                            item.localPath!,
                            preferInstagramEdits: true,
                            title: item.name,
                          )
                      : null,
                  onMove: () => onHoldItem(item),
                  onEdit: isNote ? () => onHoldItem(item) : null,
                  onDelete: () => onHoldItem(item),
                );
              },
            ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        avatar: Icon(icon, size: 14, color: selected ? AppTheme.primary : AppTheme.textSecondary),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppTheme.primary.withValues(alpha: 0.18),
        checkmarkColor: AppTheme.primary,
        labelStyle: TextStyle(
          color: selected ? AppTheme.primary : AppTheme.textSecondary,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
        backgroundColor: AppTheme.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected ? AppTheme.primary.withValues(alpha: 0.4) : AppTheme.border,
          ),
        ),
      ),
    );
  }
}

class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.folder,
    required this.itemCount,
    required this.onTap,
    required this.onLongPress,
  });

  final VaultFolder folder;
  final int itemCount;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: AppDecorations.monochromeFolderTile(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_rounded,
              color: AppTheme.textPrimary,
              size: 30,
            ),
            const SizedBox(height: 6),
            Text(
              folder.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 11,
                color: AppTheme.textPrimary,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (itemCount > 0) ...[
              const SizedBox(height: 1),
              Text(
                '$itemCount',
                style: TextStyle(fontSize: 10, color: AppTheme.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VaultItemTile extends StatelessWidget {
  const _VaultItemTile({
    required this.item,
    required this.onTap,
    this.onLongPress,
    required this.onOpenInStudio,
    this.onTeleprompter,
    this.onOpenExternal,
    required this.onMove,
    this.onEdit,
    required this.onDelete,
  });

  final VaultItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onOpenInStudio;
  final VoidCallback? onTeleprompter;
  final VoidCallback? onOpenExternal;
  final VoidCallback onMove;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isNote = item.type == VaultItemType.note;
    final isVideo = item.type == VaultItemType.video;
    final isImage = item.type == VaultItemType.image;

    return GestureDetector(
      onLongPress: onLongPress,
      child: SectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Type Icon Badge
                Container(
                  width: 36,
                  height: 36,
                  decoration: AppDecorations.iconBadge(
                    isNote
                        ? item.noteCategory.color
                        : isVideo
                            ? AppTheme.success
                            : isImage
                                ? AppTheme.primary
                                : AppTheme.accent,
                    radius: 8,
                  ),
                  child: Icon(
                    isNote
                        ? Icons.edit_note_rounded
                        : isVideo
                            ? Icons.videocam_rounded
                            : isImage
                                ? Icons.image_rounded
                                : Icons.description_rounded,
                    color: isNote
                        ? item.noteCategory.color
                        : isVideo
                            ? AppTheme.success
                            : isImage
                                ? AppTheme.primary
                                : AppTheme.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),

                // Title & Meta Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isVideo
                            ? '${item.formattedSize} · Video'
                            : isImage
                                ? '${item.formattedSize} · Image'
                                : isNote
                                    ? item.noteCategory.label
                                    : item.formattedSize,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ),

                if (isNote)
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () async {
                      if (item.noteContent != null && item.noteContent!.isNotEmpty) {
                        await Clipboard.setData(ClipboardData(text: item.noteContent!));
                        if (context.mounted) showSuccess(context, 'Copied to clipboard');
                      }
                    },
                  ),

                if (onOpenExternal != null)
                  IconButton(
                    tooltip: 'Open in Instagram Edits',
                    icon: Icon(Icons.open_in_new_rounded, size: 18, color: AppTheme.accent),
                    onPressed: onOpenExternal,
                  ),

                if (isVideo || isNote)
                  IconButton(
                    tooltip: 'Edit in Studio',
                    icon: Icon(Icons.movie_creation_outlined, size: 18, color: AppTheme.success),
                    onPressed: onOpenInStudio,
                  ),
              ],
            ),
            if (isNote && item.noteContent != null && item.noteContent!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: AppDecorations.card(color: AppTheme.background, radius: 8),
                child: Text(
                  item.noteContent!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        height: 1.3,
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
