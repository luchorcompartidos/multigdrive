import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Android y Windows: los archivos quedan en la carpeta de la app.
const bool supported = true;

String _safe(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

Future<String> saveStream(String email, String fileName, Stream<List<int>> data) async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}${Platform.pathSeparator}offline'
      '${Platform.pathSeparator}${_safe(email)}');
  if (!await dir.exists()) await dir.create(recursive: true);
  final f = File('${dir.path}${Platform.pathSeparator}${_safe(fileName)}');
  final tmp = File('${f.path}.part');
  final sink = tmp.openWrite();
  try {
    await sink.addStream(data);
  } finally {
    await sink.close();
  }
  if (await f.exists()) await f.delete();
  await tmp.rename(f.path);
  return f.path;
}

Future<void> deleteFile(String path) async {
  final f = File(path);
  if (await f.exists()) await f.delete();
}

Future<bool> exists(String path) => File(path).exists();

Future<void> openFile(String path) async {
  final r = await OpenFilex.open(path);
  if (r.type != ResultType.done) throw Exception('No se pudo abrir: ${r.message}');
}

/// Nombre del sistema para el botón "Guardar en…".
String get deviceName => Platform.isAndroid ? 'Android' : 'Windows';

/// Arma una ruta que no pise nada: "foto.jpg" → "foto (1).jpg".
Future<String> _free(String path, {bool dir = false}) async {
  bool taken(String p) => FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound;
  if (!taken(path)) return path;
  final sep = path.lastIndexOf(Platform.pathSeparator);
  final name = path.substring(sep + 1);
  final dot = dir ? -1 : name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  for (var i = 1;; i++) {
    final p = '${path.substring(0, sep + 1)}$stem ($i)$ext';
    if (!taken(p)) return p;
  }
}

/// Crea (sin pisar) la carpeta [name] dentro de [base]. Devuelve la ruta creada.
Future<String> makeLocalDir(String base, String name) async {
  final p = await _free('$base${Platform.pathSeparator}${_safe(name)}', dir: true);
  await Directory(p).create(recursive: true);
  return p;
}

/// Guarda una copia en una carpeta elegida por el usuario (sin pisar archivos que ya estén).
Future<String> writeLocalCopy(String dir, String fileName, Stream<List<int>> data) async {
  await Directory(dir).create(recursive: true);
  final path = await _free('$dir${Platform.pathSeparator}${_safe(fileName)}');
  final tmp = File('$path.part');
  final sink = tmp.openWrite();
  try {
    await sink.addStream(data);
  } catch (_) {
    await sink.close();
    if (await tmp.exists()) await tmp.delete();
    rethrow;
  }
  await sink.close();
  await tmp.rename(path);
  return path;
}

/// Carpeta temporal para preparar lo que se arrastra al Explorador.
Future<String> tempDir() async => (await getTemporaryDirectory()).path;

String get pathSeparator => Platform.pathSeparator;

Future<bool> dirExists(String path) => Directory(path).exists();
