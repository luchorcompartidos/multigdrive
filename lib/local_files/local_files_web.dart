import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:web/web.dart' as web;

import '../local_upload.dart';

/// En la web se pueden soltar archivos y carpetas desde el sistema.
bool get canDropFromSystem => true;

bool _listening = false;

/// Links que se sueltan (por ejemplo desde una pestaña de Google Drive): llegan como
/// texto, no como archivos. Se avisa con la posición para saber en qué panel cayeron.
void listenLinkDrops(void Function(String text, double x, double y) onText) {
  if (_listening) return;
  _listening = true;
  web.window.addEventListener(
      'drop',
      ((web.DragEvent e) {
        final dt = e.dataTransfer;
        if (dt == null || dt.files.length > 0) return;
        var text = dt.getData('text/uri-list');
        if (text.trim().isEmpty) text = dt.getData('text/plain');
        if (text.trim().isEmpty) return;
        e.preventDefault();
        onText(text, e.clientX.toDouble(), e.clientY.toDouble());
      }).toJS);
}

/// Lee un archivo del navegador de a pedazos (sirve para archivos grandes).
Stream<List<int>> _readBlob(web.Blob f) async* {
  const chunk = 4 * 1024 * 1024;
  final size = f.size;
  for (var o = 0; o < size; o += chunk) {
    final buf = await f.slice(o, math.min(o + chunk, size)).arrayBuffer().toDart;
    yield buf.toDart.asUint8List();
  }
}

Future<LocalPick?> pickLocalFolder() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = true;
  input.setAttribute('webkitdirectory', '');
  input.setAttribute('directory', '');
  input.style.display = 'none';
  web.document.body?.append(input);
  final done = Completer<web.FileList?>();
  input.addEventListener(
      'change',
      ((web.Event _) {
        if (!done.isCompleted) done.complete(input.files);
      }).toJS);
  input.addEventListener(
      'cancel',
      ((web.Event _) {
        if (!done.isCompleted) done.complete(null);
      }).toJS);
  input.click();
  final files = await done.future;
  input.remove();
  if (files == null || files.length == 0) return null;
  final pick = LocalPick();
  for (var i = 0; i < files.length; i++) {
    final f = files.item(i);
    if (f == null) continue;
    final relJs = (f as JSObject)['webkitRelativePath'];
    final relPath = relJs.isA<JSString>() ? (relJs as JSString).toDart : '';
    final rel = relPath.isEmpty ? f.name : relPath;
    final parts = rel.split('/').where((p) => p.isNotEmpty).toList();
    final dirs = parts.length > 1 ? parts.sublist(0, parts.length - 1) : <String>[];
    for (var k = 1; k <= dirs.length; k++) {
      pick.addDir(dirs.sublist(0, k));
    }
    pick.files.add(LocalEntry(dirs, f.name, f.size, () => _readBlob(f)));
  }
  return pick;
}

Future<LocalPick> expandDropped(List<DropItem> items) async {
  final pick = LocalPick();
  for (final it in items) {
    if (it is DropItemDirectory) {
      await addDropDirectory(it, const [], pick);
    } else {
      final size = await it.length();
      pick.files.add(LocalEntry(const [], it.name, size, () => it.openRead()));
    }
  }
  return pick;
}

/// Web: no se puede elegir una carpeta del equipo para guardar.
Future<String?> pickSaveFolder() async => null;
