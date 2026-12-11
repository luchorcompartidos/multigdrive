import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accounts.dart';
import 'actions.dart';
import 'drive_index.dart';
import 'local_files/local_files.dart' show pickSaveFolder;
import 'offline.dart';
import 'offline_storage/offline_storage.dart' as files;

/// "Guardar en Windows / Android": copia archivos y carpetas de Drive a una carpeta
/// del equipo. También prepara lo que se arrastra desde la app al Explorador de Windows.

bool get canSaveLocal => files.supported;

/// Texto del botón: "Guardar en Windows…" o "Guardar en Android…".
String get saveLocalLabel => 'Guardar en ${files.deviceName}…';

/// Arrastrar al Explorador: solo en el .exe de Windows.
bool get canDragToSystem => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

bool _usable(DriveItem it) => !it.isVirtual && !it.trashed;

/// Lo que hay que copiar: carpetas (para crearlas, aunque estén vacías) y archivos.
class _Plan {
  final folders = <DriveItem>[];
  final files = <DriveItem>[];
  int skipped = 0; // formularios, sitios, atajos… (no se pueden descargar)
  int get bytes => files.fold<int>(0, (s, f) => s + f.size);
}

_Plan _plan(AccountIndex idx, List<DriveItem> items) {
  final p = _Plan();
  void add(DriveItem it) {
    if (!_usable(it)) return;
    if (it.isFolder) {
      p.folders.add(it);
      for (final c in idx.children[it.id] ?? const <DriveItem>[]) {
        add(c);
      }
    } else if (Offline.canSave(it)) {
      p.files.add(it);
    } else {
      p.skipped++;
    }
  }

  for (final it in items) {
    add(it);
  }
  return p;
}

/// Crea las carpetas en [base] y descarga los archivos, con barra de progreso.
/// Devuelve las rutas de lo que quedó en el primer nivel (para arrastrarlas).
Future<List<String>?> _copyInto(BuildContext context, Account a, AccountIndex idx,
    List<DriveItem> items, String base, String title, String done) async {
  final p = _plan(idx, items);
  final top = items.map((e) => e.id).toSet();
  final dirOf = <String, String>{}; // carpeta de Drive → carpeta del equipo
  final topPaths = <String>[];
  for (final f in p.folders) {
    final parent = top.contains(f.id) ? base : dirOf[idx.parentOf[f.id]];
    if (parent == null) continue;
    final path = await files.makeLocalDir(parent, f.name);
    dirOf[f.id] = path;
    if (top.contains(f.id)) topPaths.add(path);
  }
  if (!context.mounted) return null;
  await runBatch(context, title, [for (final f in p.files) (a, f)], (a, f) async {
    final dir = top.contains(f.id) ? base : dirOf[idx.parentOf[f.id]];
    if (dir == null) throw Exception('sin carpeta');
    final (stream, name) = await Offline.download(a, f);
    final path = await files.writeLocalCopy(dir, name, stream);
    if (top.contains(f.id)) topPaths.add(path);
  }, done: p.skipped == 0 ? done : '$done · ${p.skipped} no se pueden descargar (formularios, atajos…)');
  return topPaths;
}

/// Botón "Guardar en Windows/Android…" (hoja de detalle y barra de selección).
Future<void> saveLocalCopies(
    BuildContext context, Account a, AccountIndex idx, List<DriveItem> items) async {
  final messenger = ScaffoldMessenger.of(context);
  final p = _plan(idx, items);
  if (p.files.isEmpty && p.folders.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('No hay nada que se pueda descargar.')));
    return;
  }
  final String? base;
  try {
    base = await pickSaveFolder();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  if (base == null || !context.mounted) return;
  final ok = await confirm(
      context,
      saveLocalLabel.replaceAll('…', ''),
      'Se guarda una copia de ${p.files.length} archivos'
          '${p.folders.isEmpty ? '' : ' (con ${p.folders.length} carpetas)'} '
          '(≈ ${formatBytes(p.bytes)}) en:\n$base\n\n'
          'Los Documentos de Google se guardan como Word/Excel/PowerPoint. '
          'No se pisa nada: si ya existe, se agrega "(1)" al nombre.',
      'Guardar');
  if (!ok || !context.mounted) return;
  await _copyInto(context, a, idx, items, base, 'Guardando en ${files.deviceName}',
      'Guardado en $base');
}

List<Widget> saveLocalButtons(
    BuildContext context, Account a, AccountIndex idx, DriveItem it, VoidCallback close) {
  if (!canSaveLocal || !_usable(it) || (!it.isFolder && !Offline.canSave(it))) return const [];
  return [
    OutlinedButton.icon(
      icon: const Icon(Icons.save_alt),
      label: Text(saveLocalLabel),
      onPressed: () {
        close();
        saveLocalCopies(context, a, idx, [it]);
      },
    ),
  ];
}

// ---------------------------------------------------------------------------
// Arrastrar al Explorador de Windows
// ---------------------------------------------------------------------------

const _channel = MethodChannel('mgd/arrastrar');

/// Lo ya preparado para arrastrar (clave: cuenta + elementos + fecha de cambio).
final Map<String, List<String>> _ready = {};
String? _dragRoot;

String _key(Account a, List<DriveItem> items) =>
    '${a.email}|${(items.map((e) => '${e.id}:${e.modified}').toList()..sort()).join(',')}';

/// ¿La ruta es algo que la app preparó para arrastrar? (para no subirlo de vuelta
/// si se suelta sobre la misma app).
bool isOwnDragPath(String path) => _dragRoot != null && path.startsWith(_dragRoot!);

Future<String> _newDragDir() async {
  final sep = files.pathSeparator;
  _dragRoot ??= '${await files.tempDir()}${sep}mgd_arrastrar';
  return files.makeLocalDir(_dragRoot!, '${DateTime.now().millisecondsSinceEpoch}');
}

/// Se llama al empezar a arrastrar el ícono ⠿. Si ya está descargado, arranca el
/// arrastre de Windows; si no, lo descarga (con progreso) y avisa que se vuelva a arrastrar.
Future<void> dragToSystem(
    BuildContext context, Account a, AccountIndex idx, List<DriveItem> items) async {
  final messenger = ScaffoldMessenger.of(context);
  final key = _key(a, items);
  final ready = _ready[key];
  if (ready != null && ready.isNotEmpty && await _allExist(ready)) {
    try {
      await _channel.invokeMethod<bool>('arrastrar', {'rutas': ready});
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo arrastrar: $e')));
    }
    return;
  }
  final p = _plan(idx, items);
  if (p.files.isEmpty && p.folders.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('No hay nada que se pueda descargar.')));
    return;
  }
  if (p.bytes > 2 * 1024 * 1024 * 1024) {
    final ok = await confirm(
        context,
        'Arrastrar al Explorador',
        'Para arrastrar hay que descargar primero ${formatBytes(p.bytes)}. '
            'Para tanto conviene "$saveLocalLabel". ¿Descargar igual?',
        'Descargar');
    if (!ok || !context.mounted) return;
  }
  final dir = await _newDragDir();
  if (!context.mounted) return;
  final paths = await _copyInto(context, a, idx, items, dir, 'Preparando para arrastrar',
      'Listo: volvé a arrastrar el ícono ⠿ al Explorador');
  if (paths != null && paths.isNotEmpty) _ready[key] = paths;
}

Future<bool> _allExist(List<String> paths) async {
  for (final p in paths) {
    if (!await files.exists(p) && !await files.dirExists(p)) return false;
  }
  return true;
}

/// Ícono ⠿ de cada fila (solo Windows): arrastrarlo al Explorador guarda una copia.
class DragToSystemHandle extends StatelessWidget {
  final Account account;
  final AccountIndex index;
  final List<DriveItem> Function() items;
  const DragToSystemHandle(
      {super.key, required this.account, required this.index, required this.items});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Arrastrar al Explorador de Windows (guarda una copia)',
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => dragToSystem(context, account, index, items()),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Icon(Icons.drag_indicator, size: 20),
          ),
        ),
      ),
    );
  }
}
