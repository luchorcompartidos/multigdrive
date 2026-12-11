import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'accounts.dart';
import 'actions.dart';
import 'drive_index.dart';
import 'offline.dart';
import 'disks.dart';
import 'drag_drop.dart';
import 'local_files/local_files.dart' show canDropFromSystem, listenLinkDrops;
import 'local_upload.dart';
import 'save_local.dart';
import 'side_tree.dart';

enum SortBy { size, name, date }

String fmtDay(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

IconData iconFor(DriveItem it) {
  if (it.id == trashId) return Icons.delete_outline;
  if (it.id == otherId) return Icons.folder_shared_outlined;
  if (it.isFolder) return Icons.folder;
  final m = it.mime;
  if (m.startsWith('image/')) return Icons.image_outlined;
  if (m.startsWith('video/')) return Icons.movie_outlined;
  if (m.startsWith('audio/')) return Icons.music_note_outlined;
  if (m.contains('pdf')) return Icons.picture_as_pdf_outlined;
  if (m.contains('spreadsheet') || m.contains('excel')) return Icons.table_chart_outlined;
  if (m.contains('presentation') || m.contains('powerpoint')) return Icons.slideshow_outlined;
  if (m.contains('document') || m.contains('word') || m.startsWith('text/')) {
    return Icons.description_outlined;
  }
  if (m.contains('zip') || m.contains('compressed') || m.contains('rar')) {
    return Icons.folder_zip_outlined;
  }
  return Icons.insert_drive_file_outlined;
}

void openInDrive(DriveItem it) {
  if (it.isVirtual) return;
  launchUrl(Uri.parse('https://drive.google.com/open?id=${it.id}'),
      mode: LaunchMode.externalApplication);
}

void showItemDetails(BuildContext context, Account account, AccountIndex idx, DriveItem it) {
  final accountTitle = account.title;
  final path = idx.pathTo(idx.parentOf[it.id] ?? topId).map((p) => p.name).join(' / ');
  // Hoja con altura máxima y desplazable: en pantallas chicas (celular) los botones
  // de abajo quedaban cortados y no se podían tocar.
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Icon(iconFor(it)),
            const SizedBox(width: 12),
            Expanded(child: Text(it.name, style: Theme.of(ctx).textTheme.titleMedium)),
          ]),
          const SizedBox(height: 12),
          Text('Cuenta: $accountTitle'),
          if (path.isNotEmpty) Text('Ubicación: $path'),
          Text(it.isFolder
              ? 'Ocupa: ${formatBytes(it.total)} · ${it.files} archivos'
              : 'Tamaño: ${formatBytes(it.size)}'
                  '${it.mine ? '' : ' · no ocupa tu espacio (no sos el dueño)'}'),
          if (it.modified > 0) Text('Modificado: ${fmtDay(it.modifiedAt)}'),
          if (it.trashed) const Text('Está en la papelera'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!it.isVirtual)
              FilledButton.icon(
                onPressed: () => openInDrive(it),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Abrir en Drive'),
              ),
            ...offlineButtons(context, account, idx, it, () => Navigator.pop(ctx)),
            ...saveLocalButtons(context, account, idx, it, () => Navigator.pop(ctx)),
            ...actionButtons(context, account, idx, it, () => Navigator.pop(ctx)),
            ...diskButtons(context, account, idx, it, () => Navigator.pop(ctx)),
            ...uploadButtons(context, account, idx, it, () => Navigator.pop(ctx)),
          ]),
        ]),
        ),
      ),
    ),
  );
}

/// Botones para subir del equipo a una carpeta (hoja de detalle de una carpeta).
List<Widget> uploadButtons(
    BuildContext context, Account a, AccountIndex idx, DriveItem folder, VoidCallback close) {
  if (!folder.isFolder || folder.isVirtual || folder.trashed) return const [];
  return [
    OutlinedButton.icon(
      icon: const Icon(Icons.upload_file),
      label: const Text('Subir archivos aquí'),
      onPressed: () {
        close();
        uploadFromDevice(context, a, idx, folder.id);
      },
    ),
    OutlinedButton.icon(
      icon: const Icon(Icons.drive_folder_upload_outlined),
      label: const Text('Subir carpeta aquí'),
      onPressed: () {
        close();
        uploadFromDevice(context, a, idx, folder.id, folder: true);
      },
    ),
  ];
}

String folderLabel(Account a, AccountIndex idx, String folderId) => folderId == idx.rootId
    ? '${a.title} · Mi unidad'
    : '"${idx.items[folderId]?.name ?? 'carpeta'}"';

/// Abre el explorador de archivos del sistema y sube lo elegido a la carpeta.
Future<void> uploadFromDevice(BuildContext context, Account a, AccountIndex idx, String folderId,
    {bool folder = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final pick = folder ? await pickLocalFolder() : await pickLocalFiles();
    if (pick == null || !context.mounted) return;
    if (pick.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('No hay nada para subir.')));
      return;
    }
    await uploadPick(context, a, idx, folderId, pick, where: folderLabel(a, idx, folderId));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e'), duration: const Duration(seconds: 6)));
  }
}

/// Menú "Subir" de la carpeta actual.
Widget uploadMenu(BuildContext context, Account a, AccountIndex idx, String folderId) =>
    PopupMenuButton<int>(
      tooltip: 'Subir a esta carpeta',
      icon: const Icon(Icons.upload),
      onSelected: (v) {
        if (v == 2) {
          askDriveLinks(context, a, idx, folderId);
        } else {
          uploadFromDevice(context, a, idx, folderId, folder: v == 1);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
            value: 0,
            child: ListTile(leading: Icon(Icons.upload_file), title: Text('Subir archivos…'))),
        PopupMenuItem(
            value: 1,
            child: ListTile(
                leading: Icon(Icons.drive_folder_upload_outlined), title: Text('Subir carpeta…'))),
        PopupMenuItem(
            value: 2,
            child: ListTile(leading: Icon(Icons.link), title: Text('Copiar desde links de Drive…'))),
      ],
    );

/// Explorador de una cuenta. Se puede abrir un segundo panel (otra cuenta u otra carpeta)
/// para arrastrar y soltar entre los dos.
class ExplorerPage extends StatefulWidget {
  final Account account;
  final AccountIndex index;
  final String startId;
  const ExplorerPage(
      {super.key, required this.account, required this.index, this.startId = topId});

  @override
  State<ExplorerPage> createState() => _ExplorerPageState();
}

class _ExplorerPageState extends State<ExplorerPage> {
  final _k1 = GlobalKey<ExplorerPaneState>();
  final _k2 = GlobalKey<ExplorerPaneState>();
  Account? _acc2;
  int _active = 1;

  bool get _split => _acc2 != null;

  List<Account> get _indexed => [
        for (final a in DriveActions.store.accounts)
          if (DriveActions.indexes.loaded[a.email] != null) a
      ];

  Future<Account?> _chooseAccount(String title) async {
    final list = _indexed;
    if (list.isEmpty) return null;
    if (list.length == 1) return list.first;
    return showDialog<Account>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final a in list)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, a),
              child: Row(children: [
                CircleAvatar(radius: 10, backgroundColor: Color(a.color)),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(a.email == widget.account.email
                        ? '${a.title} (la misma cuenta)'
                        : a.title)),
              ]),
            ),
        ],
      ),
    );
  }

  Future<void> _toggleSplit() async {
    if (_split) {
      setState(() {
        _acc2 = null;
        _active = 1;
      });
      return;
    }
    final a = await _chooseAccount('Segundo panel');
    if (a == null || !mounted) return;
    setState(() {
      _acc2 = a;
      _active = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canSplit = MediaQuery.sizeOf(context).width >= 600;
    final acc2 = _acc2;
    final idx2 = acc2 == null ? null : DriveActions.indexes.loaded[acc2.email];
    final pane1 = ExplorerPane(
      key: _k1,
      account: widget.account,
      index: widget.index,
      startId: widget.startId,
      showAccount: _split,
      onActivate: () => _active = 1,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final k = (_split && _active == 2) ? _k2 : _k1;
        if (k.currentState?.handleBack() ?? false) return;
        Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_split ? 'Dos paneles' : widget.account.title, overflow: TextOverflow.ellipsis),
          actions: [
            ValueListenableBuilder<bool>(
              valueListenable: reindexing,
              builder: (_, busy, __) => IconButton(
                tooltip: 'Actualizar: reindexar esta cuenta y después las demás',
                icon: busy
                    ? const SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
                onPressed: busy || reindexAllAccounts == null ? null : () => reindexAllAccounts!(),
              ),
            ),
            sidebarButton(context),
            if (canSplit || _split)
              IconButton(
                tooltip: _split
                    ? 'Cerrar el segundo panel'
                    : 'Segundo panel: arrastrar y soltar entre cuentas o carpetas',
                icon: Icon(_split ? Icons.close_fullscreen : Icons.vertical_split_outlined),
                onPressed: _toggleSplit,
              ),
          ],
        ),
        drawer: sidebarDrawer(context),
        body: withSidebar(
          context,
          (acc2 == null || idx2 == null)
              ? pane1
              : Row(children: [
                  Expanded(child: pane1),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ExplorerPane(
                      key: _k2,
                      account: acc2,
                      index: idx2,
                      startId: acc2.email == widget.account.email ? idx2.rootId : topId,
                      showAccount: true,
                      onActivate: () => _active = 2,
                      onChangeAccount: () async {
                        final a = await _chooseAccount('Cuenta del segundo panel');
                        if (a != null && mounted) setState(() => _acc2 = a);
                      },
                    ),
                  ),
                ]),
        ),
      ),
    );
  }
}

/// Un panel de explorador: ruta, carpeta actual, lista, selección y arrastrar/soltar.
class ExplorerPane extends StatefulWidget {
  final Account account;
  final AccountIndex index;
  final String startId;
  final bool showAccount;
  final VoidCallback? onActivate;
  final VoidCallback? onChangeAccount;
  const ExplorerPane({
    super.key,
    required this.account,
    required this.index,
    this.startId = topId,
    this.showAccount = false,
    this.onActivate,
    this.onChangeAccount,
  });

  @override
  State<ExplorerPane> createState() => ExplorerPaneState();
}

class ExplorerPaneState extends State<ExplorerPane> {
  static final Set<ExplorerPaneState> _live = {};

  late String _current = widget.startId;
  SortBy _sort = SortBy.size;
  Set<String>? _sel; // ids seleccionados (null = sin modo selección)
  bool _sysHover = false; // arrastre desde el sistema encima del panel

  /// Siempre el índice vigente (tras "Actualizar" / "Reindexar todo" se reemplaza).
  AccountIndex get idx => DriveActions.indexes.loaded[widget.account.email] ?? widget.index;
  Account get account => widget.account;

  bool _selectable(DriveItem it) => !it.isVirtual && it.mine;
  bool _draggable(DriveItem it) => !it.isVirtual && !it.trashed;

  /// Carpeta donde cae lo que se suelta en el panel (null si no se puede: Ubicaciones, papelera…).
  String? get _dropFolder {
    if (_current.startsWith('__')) return null;
    final it = idx.items[_current];
    if (it == null || it.trashed) return null;
    return _current;
  }

  /// "Atrás": cierra la selección o sube una carpeta. false si no había nada que hacer.
  bool handleBack() {
    if (_sel != null) {
      setState(() => _sel = null);
      return true;
    }
    if (_current != topId) {
      _up();
      return true;
    }
    return false;
  }

  void _activate() {
    activeAccountEmail = widget.account.email;
    widget.onActivate?.call();
  }

  void _go(String id) => setState(() {
        _current = id;
        _sel = null;
      });

  void _up() {
    setState(() => _current = idx.parentOf[_current] ?? topId);
  }

  List<DriveItem> get _selectedItems =>
      [for (final id in _sel ?? const <String>{}) if (idx.items[id] != null) idx.items[id]!];

  void _onChange() {
    if (!mounted) return;
    setState(() {
      if (!idx.items.containsKey(_current)) _current = topId;
      _sel?.removeWhere((id) => !idx.items.containsKey(id));
    });
  }

  @override
  void initState() {
    super.initState();
    _live.add(this);
    activeAccountEmail = widget.account.email;
    indexChanged.addListener(_onChange);
    listenLinkDrops(_routeLinkDrop);
  }

  @override
  void didUpdateWidget(ExplorerPane old) {
    super.didUpdateWidget(old);
    if (old.account.email != widget.account.email) {
      _current = widget.startId;
      _sel = null;
    }
  }

  @override
  void dispose() {
    _live.remove(this);
    indexChanged.removeListener(_onChange);
    super.dispose();
  }

  bool get _routeActive => ModalRoute.of(context)?.isCurrent ?? true;

  /// Links soltados en la web: van al panel que está debajo del puntero.
  static void _routeLinkDrop(String text, double x, double y) {
    for (final p in List.of(_live)) {
      if (!p.mounted || !p._routeActive) continue;
      final box = p.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      if (box.paintBounds.contains(box.globalToLocal(Offset(x, y)))) {
        p._onLinks(text);
        return;
      }
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _onLinks(String text) async {
    setState(() => _sysHover = false);
    final dest = _dropFolder;
    if (dest == null) {
      _snack('Entrá a una carpeta (por ejemplo Mi unidad) para soltar ahí.');
      return;
    }
    await dropDriveLinks(context, text, account, idx, dest);
  }

  /// Archivos o carpetas soltados desde el sistema (Explorador de Windows, escritorio…): se copian (suben).
  Future<void> _onSystemDrop(DropDoneDetails d) async {
    setState(() => _sysHover = false);
    final dest = _dropFolder;
    if (dest == null) {
      _snack('Entrá a una carpeta (por ejemplo Mi unidad) para soltar ahí.');
      return;
    }
    if (d.files.isNotEmpty && d.files.every((f) => isOwnDragPath(f.path))) {
      return; // es lo que se está arrastrando desde la app hacia el Explorador
    }
    if (d.files.isEmpty) {
      final raw = d.rawText ?? '';
      if (driveIdsIn(raw).isNotEmpty) await dropDriveLinks(context, raw, account, idx, dest);
      return;
    }
    final LocalPick pick;
    try {
      pick = await pickFromDrop(d.files);
    } catch (e) {
      if (mounted) _snack('No se pudo leer lo que soltaste: $e');
      return;
    }
    if (!mounted) return;
    if (pick.isEmpty) {
      _snack('No hay archivos para subir en lo que soltaste.');
      return;
    }
    final bytes = pick.files.fold<int>(0, (s, f) => s + f.size);
    final where = folderLabel(account, idx, dest);
    final ok = await confirm(
        context,
        'Copiar desde el equipo',
        'Se suben (copian) ${pick.files.length} archivos'
            '${pick.dirs.isEmpty ? '' : ' y ${pick.dirs.length} carpetas'} '
            '(${formatBytes(bytes)}) a $where. Los originales quedan en el equipo.',
        'Copiar acá');
    if (!ok || !mounted) return;
    await uploadPick(context, account, idx, dest, pick, where: where);
  }

  Future<void> _onDriveDrop(DriveDrag d, String destId) async {
    _activate();
    await dropDriveItems(context, d, account, idx, destId);
    if (mounted) setState(() => _sel = null);
  }

  List<DriveItem> _entries() {
    final list = _current == topId
        ? [idx.root, idx.items[otherId]!, idx.items[trashId]!]
        : List.of(idx.children[_current] ?? const <DriveItem>[]);
    if (_current != topId) {
      switch (_sort) {
        case SortBy.size:
          list.sort((a, b) => b.shownSize.compareTo(a.shownSize));
        case SortBy.name:
          list.sort((a, b) {
            if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
        case SortBy.date:
          list.sort((a, b) => b.modified.compareTo(a.modified));
      }
    }
    return list;
  }

  /// Zona donde se puede soltar lo arrastrado desde otro panel (o desde este mismo).
  Widget _driveTarget(String folderId, Widget Function(bool hover) child) {
    return DragTarget<DriveDrag>(
      onWillAcceptWithDetails: (d) => canDropInto(d.data, account, folderId, idx),
      onAcceptWithDetails: (d) => _onDriveDrop(d.data, folderId),
      builder: (context, candidate, _) => child(candidate.isNotEmpty),
    );
  }

  Widget _dragFeedback(List<DriveItem> items) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(8),
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(items.length == 1 ? iconFor(items.first) : Icons.layers, color: cs.onPrimaryContainer),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(items.length == 1 ? items.first.name : '${items.length} elementos',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onPrimaryContainer)),
          ),
        ]),
      ),
    );
  }

  Widget _selectionBar(BuildContext context) {
    final items = _selectedItems;
    final bytes = items.fold<int>(0, (s, it) => s + it.total);
    final inTrash = items.isNotEmpty && items.every((it) => it.trashed);
    final pairs = [for (final it in items) (account, it)];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          child: Row(children: [
            Expanded(child: Text('${items.length} seleccionados · ${formatBytes(bytes)}')),
            if (inTrash)
              FilledButton.tonalIcon(
                icon: const Icon(Icons.restore_from_trash),
                label: const Text('Restaurar'),
                onPressed: () async {
                  await runBatch(context, 'Restaurando', pairs,
                      (a, it) => DriveActions.setTrashed(a, it, false),
                      done: 'Restaurados');
                  if (mounted) setState(() => _sel = null);
                },
              )
            else ...[
              IconButton(
                tooltip: 'Mover a otra carpeta',
                icon: const Icon(Icons.drive_file_move_outline),
                onPressed: items.isEmpty
                    ? null
                    : () async {
                        final dest = await pickFolderFor(context, idx, items);
                        if (dest == null || !context.mounted) return;
                        await runBatch(context, 'Moviendo', pairs,
                            (a, it) => DriveActions.move(a, it, dest), done: 'Movidos');
                        if (mounted) setState(() => _sel = null);
                      },
              ),
              if (canSaveLocal)
                IconButton(
                  tooltip: saveLocalLabel,
                  icon: const Icon(Icons.save_alt),
                  onPressed: items.isEmpty
                      ? null
                      : () async {
                          await saveLocalCopies(context, account, idx, items);
                          if (mounted) setState(() => _sel = null);
                        },
                ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Papelera'),
                onPressed: items.isEmpty
                    ? null
                    : () async {
                        if (!await confirm(context, 'Mover a la papelera',
                            '¿Mandar ${items.length} elementos (${formatBytes(bytes)}) a la papelera?',
                            'A la papelera')) {
                          return;
                        }
                        if (!context.mounted) return;
                        await runBatch(context, 'Mandando a la papelera', pairs,
                            (a, it) => DriveActions.setTrashed(a, it, true),
                            done: 'Enviados a la papelera');
                        if (mounted) setState(() => _sel = null);
                      },
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, DriveItem it, DriveItem? here) {
    final parentTotal = here?.total ?? 0;
    final share = (parentTotal > 0 && it.isFolder) ? it.total / parentTotal : null;
    final selecting = _sel != null && _selectable(it);
    final cs = Theme.of(context).colorScheme;

    Widget tile(bool hover) => ListTile(
          tileColor: hover ? cs.primaryContainer.withValues(alpha: 0.6) : null,
          leading: selecting
              ? Checkbox(
                  value: _sel!.contains(it.id),
                  onChanged: (v) =>
                      setState(() => v == true ? _sel!.add(it.id) : _sel!.remove(it.id)),
                )
              : Icon(iconFor(it), color: it.isFolder ? cs.primary : null),
          title: Text(it.name, overflow: TextOverflow.ellipsis),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([
              if (it.isFolder) '${it.files} archivos',
              if (it.modified > 0) fmtDay(it.modifiedAt),
              if (!it.isFolder && !it.mine) 'no es tuyo',
            ].join(' · ')),
            if (share != null && share > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: LinearProgressIndicator(value: share, minHeight: 4),
              ),
          ]),
          trailing: Text(formatBytes(it.shownSize)),
          onTap: selecting
              ? () => setState(
                  () => _sel!.contains(it.id) ? _sel!.remove(it.id) : _sel!.add(it.id))
              : it.isFolder
                  ? () => _go(it.id)
                  : () => showItemDetails(context, account, idx, it),
          onLongPress: () => showItemDetails(context, account, idx, it),
        );

    final droppable = it.isFolder && !it.id.startsWith('__') && !it.trashed;
    Widget w = droppable ? _driveTarget(it.id, tile) : tile(false);
    if (!_draggable(it)) return w;
    final items = (_sel != null && _sel!.contains(it.id)) ? _selectedItems : [it];
    final drag = Draggable<DriveDrag>(
      data: DriveDrag(account, idx, items),
      // con el dedo, el arrastre empieza moviendo hacia el costado (hacia arriba/abajo se desplaza la lista)
      affinity: defaultTargetPlatform == TargetPlatform.android ? Axis.horizontal : null,
      feedback: _dragFeedback(items),
      childWhenDragging: Opacity(opacity: 0.4, child: w),
      onDragStarted: _activate,
      child: w,
    );
    if (!canDragToSystem) return drag;
    // Windows: el ícono ⠿ (fuera del arrastre interno) lleva copias al Explorador.
    return Row(children: [
      Expanded(child: drag),
      DragToSystemHandle(
        account: account,
        index: idx,
        items: () => (_sel != null && _sel!.contains(it.id)) ? _selectedItems : [it],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries();
    final path = _current == topId ? <DriveItem>[] : idx.pathTo(_current);
    final here = _current == topId ? null : idx.items[_current];
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final dropFolder = _dropFolder;

    final body = Column(children: [
      if (widget.showAccount)
        Material(
          color: Color(account.color).withValues(alpha: 0.12),
          child: InkWell(
            onTap: widget.onChangeAccount,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: Row(children: [
                CircleAvatar(radius: 7, backgroundColor: Color(account.color)),
                const SizedBox(width: 8),
                Expanded(child: Text(account.title, overflow: TextOverflow.ellipsis, style: t.titleSmall)),
                if (widget.onChangeAccount != null) const Icon(Icons.swap_horiz, size: 18),
              ]),
            ),
          ),
        ),
      SizedBox(
        height: 48,
        child: Row(children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                TextButton(onPressed: () => _go(topId), child: const Text('Ubicaciones')),
                for (final p in path) ...[
                  const Icon(Icons.chevron_right, size: 18),
                  _driveTarget(
                    p.id,
                    (hover) => Container(
                      color: hover ? cs.primaryContainer : null,
                      child: TextButton(
                        onPressed: () => _go(p.id),
                        child: Text(p.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_current != topId)
            IconButton(
              tooltip: _sel == null ? 'Seleccionar varios' : 'Terminar selección',
              icon: Icon(_sel == null ? Icons.checklist : Icons.close),
              onPressed: () => setState(() => _sel = _sel == null ? <String>{} : null),
            ),
          if (_sel != null)
            IconButton(
              tooltip: 'Seleccionar todo',
              icon: const Icon(Icons.select_all),
              onPressed: () => setState(() => _sel = {
                    for (final it in _entries())
                      if (_selectable(it)) it.id
                  }),
            ),
          PopupMenuButton<SortBy>(
            tooltip: 'Ordenar',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: SortBy.size, child: Text('Por tamaño')),
              PopupMenuItem(value: SortBy.name, child: Text('Por nombre')),
              PopupMenuItem(value: SortBy.date, child: Text('Por fecha')),
            ],
          ),
        ]),
      ),
      if (here != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(children: [
            Expanded(
                child: Text('${formatBytes(here.total)} · ${here.files} archivos',
                    style: t.titleSmall)),
            if (here.id == trashId && here.files > 0)
              TextButton.icon(
                onPressed: () async {
                  if (await confirm(
                      context,
                      'Vaciar papelera',
                      'Se borran DEFINITIVAMENTE ${here.files} archivos '
                          '(${formatBytes(here.total)}) de ${account.title}. '
                          'No se puede deshacer.',
                      'Vaciar')) {
                    if (!context.mounted) return;
                    runAction(context, 'Papelera vaciada', () => DriveActions.emptyTrash(account));
                  }
                },
                icon: const Icon(Icons.delete_forever, size: 18),
                label: const Text('Vaciar papelera'),
              ),
            if (dropFolder != null) ...[
              IconButton(
                tooltip: 'Nueva carpeta',
                icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: () async {
                  final name = await askText(context, 'Nueva carpeta', 'Nombre', '');
                  if (name == null || name.isEmpty || !context.mounted) return;
                  runAction(context, 'Carpeta creada: $name',
                      () => FolderOps.createFolder(account, here.id, name));
                },
              ),
              uploadMenu(context, account, idx, here.id),
            ],
            if (!here.isVirtual)
              IconButton(
                tooltip: 'Abrir en Drive',
                onPressed: () => openInDrive(here),
                icon: const Icon(Icons.open_in_new),
              ),
          ]),
        ),
      const Divider(height: 1),
      Expanded(
        child: _driveTarget(
          dropFolder ?? topId,
          (hover) => Container(
            decoration: (hover || _sysHover)
                ? BoxDecoration(border: Border.all(color: cs.primary, width: 2))
                : null,
            child: entries.isEmpty
                ? Center(
                    child: Text(dropFolder != null && canDropFromSystem
                        ? 'Carpeta vacía\nArrastrá archivos o carpetas acá para copiarlos'
                        : 'Carpeta vacía',
                        textAlign: TextAlign.center))
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, i) => _row(context, entries[i], here),
                  ),
          ),
        ),
      ),
      if (_sel != null) _selectionBar(context),
    ]);

    return Listener(
      onPointerDown: (_) => _activate(),
      child: DropTarget(
        enable: canDropFromSystem && _routeActive,
        onDragEntered: (_) {
          if (_dropFolder != null) setState(() => _sysHover = true);
        },
        onDragExited: (_) => setState(() => _sysHover = false),
        onDragDone: _onSystemDrop,
        child: body,
      ),
    );
  }
}

class _Hit {
  final Account account;
  final AccountIndex index;
  final DriveItem item;
  _Hit(this.account, this.index, this.item);
}

/// Búsqueda por nombre en todas las cuentas indexadas.
class SearchPage extends StatefulWidget {
  final List<Account> accounts;
  final IndexStore indexes;
  const SearchPage({super.key, required this.accounts, required this.indexes});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _limit = 300;
  List<_Hit> _hits = [];
  int _found = 0;
  String _q = '';

  void _onChange() {
    if (mounted) _search(_q);
  }

  @override
  void initState() {
    super.initState();
    indexChanged.addListener(_onChange);
  }

  @override
  void dispose() {
    indexChanged.removeListener(_onChange);
    super.dispose();
  }

  void _search(String q) {
    _q = q.trim();
    final words = normalize(_q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final hits = <_Hit>[];
    if (words.isNotEmpty && _q.length >= 2) {
      for (final a in widget.accounts) {
        final idx = widget.indexes.loaded[a.email];
        if (idx == null) continue;
        for (final it in idx.items.values) {
          if (it.isVirtual) continue;
          final n = normalize(it.name);
          if (words.every(n.contains)) hits.add(_Hit(a, idx, it));
        }
      }
      hits.sort((x, y) => y.item.shownSize.compareTo(x.item.shownSize));
    }
    setState(() {
      _found = hits.length;
      _hits = hits.take(_limit).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final indexed = widget.accounts.where((a) => widget.indexes.loaded.containsKey(a.email)).length;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'Buscar en todas las cuentas', border: InputBorder.none),
          onChanged: _search,
        ),
        actions: [sidebarButton(context)],
      ),
      drawer: sidebarDrawer(context),
      body: withSidebar(context, Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _q.length < 2
                  ? 'Busca por nombre en $indexed de ${widget.accounts.length} cuentas indexadas.'
                  : '$_found resultados${_found > _limit ? ' (se muestran los $_limit más pesados)' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: _hits.length,
            itemBuilder: (context, i) {
              final h = _hits[i];
              final it = h.item;
              final parentId = h.index.parentOf[it.id] ?? topId;
              final path = h.index.pathTo(parentId).map((p) => p.name).join(' / ');
              return ListTile(
                leading: Icon(iconFor(it), color: Color(h.account.color)),
                title: Text(it.name, overflow: TextOverflow.ellipsis),
                subtitle: Text('${h.account.title} · $path',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Text(formatBytes(it.shownSize)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ExplorerPage(
                        account: h.account,
                        index: h.index,
                        startId: it.isFolder ? it.id : parentId),
                  ),
                ),
                onLongPress: () => showItemDetails(context, h.account, h.index, it),
              );
            },
          ),
        ),
      ])),
    );
  }
}
