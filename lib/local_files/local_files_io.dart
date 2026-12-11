import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../local_upload.dart';

/// Soltar archivos del sistema: Windows (Explorador, escritorio). En Android el
/// sistema no deja leer lo que llega de otra app con este método, así que va apagado.
bool get canDropFromSystem => !Platform.isAndroid;

/// Los links de Drive que se sueltan solo se reciben en la web.
void listenLinkDrops(void Function(String text, double x, double y) onText) {}

String _base(String path) {
  final parts = path.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}

Future<void> _walk(Directory dir, List<String> here, LocalPick pick) async {
  pick.addDir(here);
  List<FileSystemEntity> list;
  try {
    list = await dir.list(followLinks: false).toList();
  } catch (_) {
    return; // carpeta sin permiso: se saltea
  }
  for (final e in list) {
    final name = _base(e.path);
    if (e is Directory) {
      await _walk(e, [...here, name], pick);
    } else if (e is File) {
      try {
        final size = await e.length();
        pick.files.add(LocalEntry(here, name, size, () => e.openRead()));
      } catch (_) {}
    }
  }
}

Future<bool> _storagePermission() async {
  if (!Platform.isAndroid) return true;
  if (await Permission.manageExternalStorage.isGranted) return true;
  final r = await Permission.manageExternalStorage.request();
  if (r.isGranted) return true;
  final s = await Permission.storage.request();
  return s.isGranted;
}

Future<LocalPick?> pickLocalFolder() async {
  final path = await FilePicker.platform.getDirectoryPath();
  if (path == null) return null;
  if (!await _storagePermission()) {
    throw Exception('Sin permiso para leer los archivos del equipo.');
  }
  final pick = LocalPick();
  await _walk(Directory(path), [_base(path)], pick);
  return pick;
}

Future<LocalPick> expandDropped(List<DropItem> items) async {
  final pick = LocalPick();
  for (final it in items) {
    if (it is DropItemDirectory) {
      await addDropDirectory(it, const [], pick);
      continue;
    }
    final type = FileSystemEntity.typeSync(it.path);
    if (type == FileSystemEntityType.directory) {
      await _walk(Directory(it.path), [_base(it.path)], pick);
    } else if (type == FileSystemEntityType.file) {
      final f = File(it.path);
      pick.files.add(LocalEntry(const [], _base(it.path), await f.length(), () => f.openRead()));
    }
  }
  return pick;
}

/// Carpeta del equipo donde guardar copias (null si se cancela).
Future<String?> pickSaveFolder() async {
  final path = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Guardar en…');
  if (path == null) return null;
  if (!await _storagePermission()) {
    throw Exception('Sin permiso para guardar archivos en el equipo.');
  }
  return path;
}
