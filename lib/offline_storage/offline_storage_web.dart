/// Web: no se guardan archivos sin conexión.
const bool supported = false;

Future<String> saveStream(String email, String fileName, Stream<List<int>> data) async =>
    throw UnsupportedError('No disponible en la web');

Future<void> deleteFile(String path) async {}

Future<bool> exists(String path) async => false;

Future<void> openFile(String path) async {}

String get deviceName => 'el equipo';

Future<String> makeLocalDir(String base, String name) async =>
    throw UnsupportedError('No disponible en la web');

Future<String> writeLocalCopy(String dir, String fileName, Stream<List<int>> data) async =>
    throw UnsupportedError('No disponible en la web');

Future<String> tempDir() async => throw UnsupportedError('No disponible en la web');

String get pathSeparator => '/';

Future<bool> dirExists(String path) async => false;
