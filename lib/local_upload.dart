import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'accounts.dart';
import 'actions.dart';
import 'drive_index.dart';
import 'local_files/local_files.dart' as lf;
import 'upload.dart';

/// Un archivo del equipo para subir: carpetas (relativas) donde va y cómo leerlo.
class LocalEntry {
  final List<String> dirs;
  final String name;
  final int size;
  final Stream<List<int>> Function() open;
  LocalEntry(this.dirs, this.name, this.size, this.open);
}

/// Lo elegido o arrastrado: archivos y carpetas (también las vacías, para crearlas igual).
class LocalPick {
  final List<LocalEntry> files = [];
  final Set<String> _dirKeys = {};
  final List<List<String>> dirs = [];

  void addDir(List<String> path) {
    if (path.isEmpty) return;
    if (_dirKeys.add(path.join('\u0000'))) dirs.add(List.of(path));
  }

  bool get isEmpty => files.isEmpty && dirs.isEmpty;
}

/// Recorre una carpeta que llegó arrastrada con sus hijos ya leídos (web).
Future<void> addDropDirectory(DropItemDirectory d, List<String> parent, LocalPick pick) async {
  final here = [...parent, d.name];
  pick.addDir(here);
  for (final c in d.children) {
    if (c is DropItemDirectory) {
      await addDropDirectory(c, here, pick);
    } else {
      final size = await c.length();
      pick.files.add(LocalEntry(here, c.name, size, () => c.openRead()));
    }
  }
}

/// Elegir archivos con el explorador del sistema (Windows, Android y web).
Future<LocalPick?> pickLocalFiles() async {
  final picked = await FilePicker.platform.pickFiles(allowMultiple: true, withReadStream: true);
  if (picked == null || picked.files.isEmpty) return null;
  final pick = LocalPick();
  for (final f in picked.files) {
    final s = f.readStream;
    if (s == null) continue;
    var used = false;
    pick.files.add(LocalEntry(const [], f.name, f.size, () {
      // el stream de file_picker se puede leer una sola vez
      if (used) throw Exception('No se pudo volver a leer "${f.name}"');
      used = true;
      return s;
    }));
  }
  return pick;
}

/// Elegir una carpeta completa con el explorador del sistema.
Future<LocalPick?> pickLocalFolder() => lf.pickLocalFolder();

/// Sube lo elegido/arrastrado a [parentId] de la cuenta, respetando las subcarpetas.
Future<void> uploadPick(BuildContext context, Account a, AccountIndex idx, String parentId,
    LocalPick pick, {String? where}) async {
  if (pick.isEmpty) return;
  final bytes = pick.files.fold<int>(0, (s, f) => s + f.size);
  final q = a.quota;
  if (q != null && q.limit != null && q.limit! - q.usage < bytes) {
    final ok = await confirm(
        context,
        'Puede no haber lugar',
        'Vas a subir ${formatBytes(bytes)} y a ${a.title} le quedan '
            '${formatBytes(q.limit! - q.usage)} libres. ¿Probar igual?',
        'Subir igual');
    if (!ok || !context.mounted) return;
  }
  await runWithReport(context, 'Subiendo a ${where ?? a.title}', (progress) async {
    final r = CopyReport()..total = pick.dirs.length + pick.files.length;
    progress(r);
    final made = <String, String>{}; // ruta de carpetas → id en Drive
    Future<String> folderFor(List<String> dirs) async {
      if (dirs.isEmpty) return parentId;
      final key = dirs.join('\u0000');
      final known = made[key];
      if (known != null) return known;
      final id = await ensureFolderPath(a, idx, parentId, dirs);
      made[key] = id;
      return id;
    }

    // 1) carpetas (así también se crean las vacías)
    for (final d in pick.dirs) {
      try {
        await folderFor(d);
      } catch (_) {
        r.failed.add('${d.last}/');
      }
      r.done++;
      progress(r);
    }
    // 2) archivos
    for (final f in pick.files) {
      try {
        final parent = await folderFor(f.dirs);
        await uploadFile(a, parent, f.name, f.size, f.open());
      } catch (_) {
        r.failed.add(f.name);
      }
      r.done++;
      progress(r);
    }
    await DriveActions.notifyChanged(a.email);
    try {
      await DriveActions.store.refreshQuota(a);
    } catch (_) {}
    return r;
  },
      (r) => 'Subido a ${where ?? a.title}: ${pick.files.length} archivos'
          '${pick.dirs.isEmpty ? '' : ' en ${pick.dirs.length} carpetas'} (${formatBytes(bytes)})');
}

/// Lo que llegó al soltar archivos/carpetas del equipo (Explorador de Windows, escritorio, navegador).
Future<LocalPick> pickFromDrop(List<DropItem> items) => lf.expandDropped(items);
