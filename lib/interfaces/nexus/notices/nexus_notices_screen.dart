import 'dart:async';

import 'package:flutter/material.dart';

import '../../../utils/time_format.dart';
import '../../interface_preferences.dart';
import '../design/nexus_components.dart';
import '../design/nexus_tokens.dart';
import '../nexus_routes.dart';
import '../nexus_shell.dart';
import 'nexus_notices.dart';

/// Campana de la barra superior con los avisos sin leer.
class NexusNoticeBell extends StatelessWidget {
  final NexusNoticeCenter center;
  final VoidCallback onPressed;
  const NexusNoticeBell({
    super.key,
    required this.center,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: center,
    builder: (context, _) {
      final unread = center.unread;
      return IconButton(
        tooltip: unread == 0 ? 'Avisos' : 'Avisos, $unread sin leer',
        onPressed: onPressed,
        icon: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: Icon(
            unread > 0
                ? Icons.notifications_rounded
                : Icons.notifications_none_rounded,
          ),
        ),
      );
    },
  );
}

/// Centro de avisos: lo que Yoma detectó en este teléfono.
class NexusNoticesScreen extends StatefulWidget {
  final NexusNoticeCenter center;
  const NexusNoticesScreen({super.key, required this.center});

  @override
  State<NexusNoticesScreen> createState() => _NexusNoticesScreenState();
}

class _NexusNoticesScreenState extends State<NexusNoticesScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.center.refresh());
  }

  void _open(NexusNotice notice) {
    final center = widget.center;
    center.markRead([notice.id]);
    final shell = NexusShellScope.of(context);
    final navigator = Navigator.of(context);
    switch (notice.kind) {
      case NexusNoticeKind.chapters || NexusNoticeKind.episodes:
        final universe = notice.universe!;
        final target = notice.target;
        navigator.pop();
        shell.openInUniverse(universe, (navigator) {
          if (target == null) return;
          if (universe == NexusUniverse.anime) {
            NexusAnimeRoutes.on(shell, navigator).detail(target);
          } else {
            NexusMangaRoutes.detailOn(navigator, target);
          }
        });
      case NexusNoticeKind.downloaded || NexusNoticeKind.downloadFailed:
        navigator.pop();
        shell.selectTab(NexusTab.downloads);
      case NexusNoticeKind.sync:
        navigator.pop();
        shell.selectTab(NexusTab.profile);
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.center;
    final gutter = NexusSpacing.gutter(MediaQuery.sizeOf(context).width);
    return ListenableBuilder(
      listenable: center,
      builder: (context, _) {
        final notices = center.notices;
        return Scaffold(
          backgroundColor: NexusScope.of(context).palette.background,
          appBar: AppBar(
            title: const Text('Avisos'),
            actions: [
              if (center.unread > 0)
                TextButton(
                  onPressed: center.markAllRead,
                  child: const Text('Marcar todo como leído'),
                ),
            ],
          ),
          body: !center.loaded
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: center.refresh,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      NexusSpacing.sm,
                      gutter,
                      NexusSpacing.section,
                    ),
                    children: [
                      if (notices.isEmpty)
                        const NexusMessage(
                          icon: Icons.notifications_none_rounded,
                          title: 'Sin avisos',
                          detail:
                              'Aquí aparecen los capítulos nuevos de tus '
                              'favoritos, los episodios nuevos de lo que ves, '
                              'las descargas y los errores de sincronización.',
                        )
                      else
                        for (final notice in notices)
                          _NoticeTile(
                            notice: notice,
                            read: center.isRead(notice),
                            time: center.timeOf(notice),
                            onTap: () => _open(notice),
                          ),
                      const SizedBox(height: NexusSpacing.lg),
                      Text(
                        'Los avisos son locales: salen de lo que Yoma '
                        'comprueba en este teléfono (novedades de favoritos y '
                        'de «Viendo» en MyAnimeList, descargas y '
                        'sincronización). No hay avisos enviados por un '
                        'servidor. Los leídos se quitan a los 7 días.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _NoticeTile extends StatelessWidget {
  final NexusNotice notice;
  final bool read;
  final int time;
  final VoidCallback onTap;
  const _NoticeTile({
    required this.notice,
    required this.read,
    required this.time,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scope = NexusScope.of(context);
    final text = Theme.of(context).textTheme;
    final color = switch (notice.universe) {
      NexusUniverse.anime => NexusColors.anime,
      NexusUniverse.manga => NexusColors.manga,
      null => NexusColors.myAnimeList,
    };
    final failed =
        notice.kind == NexusNoticeKind.downloadFailed ||
        notice.kind == NexusNoticeKind.sync;
    final icon = switch (notice.kind) {
      NexusNoticeKind.chapters => Icons.menu_book_rounded,
      NexusNoticeKind.episodes => Icons.live_tv_rounded,
      NexusNoticeKind.downloaded => Icons.download_done_rounded,
      NexusNoticeKind.downloadFailed => Icons.error_outline_rounded,
      NexusNoticeKind.sync => Icons.sync_problem_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: NexusSpacing.sm),
      child: Material(
        color: read ? Colors.transparent : scope.palette.surface,
        borderRadius: BorderRadius.circular(NexusRadii.md),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: .16),
            foregroundColor: failed
                ? Theme.of(context).colorScheme.error
                : color,
            child: Icon(icon, size: 20),
          ),
          title: Text(
            notice.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: read
                ? text.bodyLarge
                : text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            [notice.body, if (time > 0) formatTimeAgo(time)].join(' · '),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: read
              ? null
              : Semantics(
                  label: 'Sin leer',
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
