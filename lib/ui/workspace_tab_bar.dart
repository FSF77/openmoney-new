import 'package:flutter/material.dart';
import '../services/cloud_sync_service.dart';
import '../services/native_file_picker.dart';
import '../workspace/workspace_descriptor.dart';
import '../workspace/workspace_manager.dart';
import 'modals/cloud_account_modal.dart';
import 'theme/liquid_glass.dart';

class WorkspaceTabBar extends StatelessWidget {
  final WorkspaceManager manager;
  final GlobalKey<PopupMenuButtonState<String>>? addMenuKey;

  const WorkspaceTabBar({
    super.key,
    required this.manager,
    this.addMenuKey,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([manager, CloudSyncService.instance]),
      builder: (context, _) {
        final store = manager.activeStore;
        final colors = OpenMoneyColors(store.isDarkMode);
        final tabs = manager.tabs;
        final activeId = manager.activeId;
        final cloud = CloudSyncService.instance;

        return Container(
          height: 36,
          decoration: BoxDecoration(
            color: colors.bgSecondary,
            border: Border(
              bottom: BorderSide(color: colors.borderGlass),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: ReorderableListView.builder(
                  scrollDirection: Axis.horizontal,
                  buildDefaultDragHandles: false,
                  onReorderItem: manager.moveTab,
                  proxyDecorator: (child, index, animation) {
                    return Material(
                      color: Colors.transparent,
                      elevation: 4,
                      borderRadius: BorderRadius.circular(8),
                      child: child,
                    );
                  },
                  itemCount: tabs.length,
                  itemBuilder: (context, index) {
                    final tab = tabs[index];
                    final isActive = tab.id == activeId;
                    return ReorderableDragStartListener(
                      key: ValueKey(tab.id),
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _WorkspaceTabItem(
                          tab: tab,
                          index: index,
                          isActive: isActive,
                          canClose: tabs.length > 1,
                          colors: colors,
                          cloudState: isActive && tab.kind == WorkspaceKind.cloud
                              ? cloud.state
                              : null,
                          onTap: () => manager.activate(tab.id),
                          onClose: () => manager.close(tab.id),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 6),
              _AddWorkspaceButton(
                key: const Key('workspace_add_button'),
                menuKey: addMenuKey,
                manager: manager,
                colors: colors,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkspaceTabItem extends StatelessWidget {
  final WorkspaceDescriptor tab;
  final int index;
  final bool isActive;
  final bool canClose;
  final OpenMoneyColors colors;
  final CloudSyncState? cloudState;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _WorkspaceTabItem({
    required this.tab,
    required this.index,
    required this.isActive,
    required this.canClose,
    required this.colors,
    required this.cloudState,
    required this.onTap,
    required this.onClose,
  });

  Color _syncDotColor(CloudSyncState state) {
    switch (state) {
      case CloudSyncState.synced:
        return colors.income;
      case CloudSyncState.connecting:
      case CloudSyncState.syncing:
        return colors.accent;
      case CloudSyncState.error:
      case CloudSyncState.conflict:
        return colors.expense;
      case CloudSyncState.disconnected:
        return colors.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCloud = tab.kind == WorkspaceKind.cloud;
    final tooltipText = isCloud
        ? (tab.email?.isNotEmpty == true ? tab.email! : tab.title)
        : (tab.path ?? tab.title);

    return Tooltip(
      message: '$tooltipText  (⌘/Ctrl+${index + 1})',
      waitDuration: const Duration(milliseconds: 500),
      child: Center(
        child: Material(
          color: isActive
              ? colors.accent.withValues(alpha: 0.14)
              : colors.surfaceGlass.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Container(
              height: 28,
              constraints: const BoxConstraints(maxWidth: 220, minWidth: 100),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isActive
                      ? colors.accent.withValues(alpha: 0.55)
                      : colors.borderGlass,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isCloud
                        ? Icons.cloud_outlined
                        : Icons.description_outlined,
                    size: 14,
                    color: isActive ? colors.accent : colors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      tab.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w500,
                        color:
                            isActive ? colors.textPrimary : colors.textSecondary,
                      ),
                    ),
                  ),
                  if (cloudState != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _syncDotColor(cloudState!),
                      ),
                    ),
                  ],
                  if (canClose) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: onClose,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.close,
                          size: 13,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddWorkspaceButton extends StatelessWidget {
  final GlobalKey<PopupMenuButtonState<String>>? menuKey;
  final WorkspaceManager manager;
  final OpenMoneyColors colors;

  const _AddWorkspaceButton({
    super.key,
    this.menuKey,
    required this.manager,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final canAdd = manager.canAddTab;
    if (!canAdd) {
      return Tooltip(
        message: 'Limite de ${WorkspaceManager.maxTabs} abas atingido',
        child: IconButton(
          visualDensity: VisualDensity.compact,
          iconSize: 17,
          onPressed: null,
          icon: Icon(Icons.add, color: colors.textMuted),
        ),
      );
    }

    final cloud = CloudSyncService.instance;
    final store = manager.activeStore;
    final openKeys = manager.tabs.map((t) => t.identityKey).toSet();

    return Tooltip(
      message: 'Nova aba (⌘/Ctrl+T)',
      child: PopupMenuButton<String>(
        key: menuKey,
        padding: EdgeInsets.zero,
        tooltip: '',
        icon: Icon(Icons.add, size: 18, color: colors.textPrimary),
        onSelected: (value) async {
          if (value.startsWith('cloud:')) {
            final uid = value.substring('cloud:'.length);
            await manager.openCloud(uid);
          } else if (value.startsWith('local:')) {
            final path = value.substring('local:'.length);
            await manager.openLocal(path);
          } else if (value == 'pick_local') {
            final selected = await NativeFilePicker.pickFile(
              title: 'Abrir Base de Dados OpenMoney (.json)',
              allowedExtensions: ['json'],
            );
            if (selected != null && selected.isNotEmpty) {
              await manager.openLocal(selected);
            }
          } else if (value == 'connect_cloud') {
            if (context.mounted) {
              showCloudAccountModal(context, store);
            }
          }
        },
        itemBuilder: (context) {
          final items = <PopupMenuEntry<String>>[];

          if (cloud.savedAccounts.isNotEmpty) {
            items.add(
              const PopupMenuItem<String>(
                enabled: false,
                height: 28,
                child: Text(
                  'Contas Cloud Salvas',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            );
            for (final acc in cloud.savedAccounts) {
              final isOpen = openKeys.contains('cloud:${acc.userId}');
              final label = acc.name.trim().isNotEmpty
                  ? '${acc.name.trim()} (${acc.email})'
                  : acc.email;
              items.add(
                PopupMenuItem<String>(
                  value: 'cloud:${acc.userId}',
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_outlined,
                        size: 16,
                        color: isOpen ? colors.accent : colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (isOpen)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            'aberta',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }
            items.add(const PopupMenuDivider());
          }

          final localRecents = store.recentFiles
              .where((r) => !r.path.startsWith('cloud://'))
              .take(6)
              .toList();
          if (localRecents.isNotEmpty) {
            items.add(
              const PopupMenuItem<String>(
                enabled: false,
                height: 28,
                child: Text(
                  'Bases Locais Recentes',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            );
            for (final rf in localRecents) {
              final key =
                  'local:${WorkspaceDescriptor.canonicalLocalPath(rf.path)}';
              final isOpen = openKeys.contains(key);
              items.add(
                PopupMenuItem<String>(
                  value: 'local:${rf.path}',
                  child: Row(
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 16,
                        color: isOpen ? colors.accent : colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          rf.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (isOpen)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            'aberta',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }
            items.add(const PopupMenuDivider());
          }

          items.add(
            const PopupMenuItem<String>(
              value: 'pick_local',
              child: Row(
                children: [
                  Icon(Icons.folder_open_outlined, size: 16),
                  SizedBox(width: 8),
                  Text('Abrir arquivo local…', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          );
          items.add(
            const PopupMenuItem<String>(
              value: 'connect_cloud',
              child: Row(
                children: [
                  Icon(Icons.person_add_alt_1_outlined, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'Conectar outra conta Cloud…',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          );

          return items;
        },
      ),
    );
  }
}
