import 'package:flutter/material.dart';

import 'accounts.dart';
import 'actions.dart';
import 'drive_index.dart';

/// Lo que se arrastra entre paneles de la app: elementos de una cuenta.
class DriveDrag {
  final Account account;
  final AccountIndex index;
  final List<DriveItem> items;
  DriveDrag(this.account, this.index, this.items);
}

/// ¿Se puede soltar [d] en la carpeta [destId] de la cuenta [to]?
bool canDropInto(DriveDrag d, Account to, String destId, AccountIndex toIdx) {
  if (destId.startsWith('__')) return false; // Ubicaciones, Compartidos, Papelera
  final dest = toIdx.items[destId];
  if (dest == null || dest.trashed) return false;
  if (d.account.email != to.email) return true;
  for (final it in d.items) {
    if (it.id == destId) return false;
    if (it.isFolder && toIdx.descendants(it.id).contains(destId)) return false;
  }
  // todos ya están ahí: no hay nada que hacer
  return !d.items.every((it) => (it.parent ?? toIdx.rootId) == destId);
}

String _what(List<DriveItem> items) {
  if (items.length == 1) return '${items.first.isFolder ? 'la carpeta' : 'el archivo'} "${items.first.name}"';
  return '${items.length} elementos';
}

/// Pregunta Copiar o Mover, con la opción más razonable marcada.
/// Devuelve true = mover, false = copiar, null = cancelar.
Future<bool?> askCopyOrMove(BuildContext context,
    {required String title,
    required String text,
    required bool moveFirst,
    bool canMove = true,
    String? moveNote}) {
  Widget btn(bool primary, VoidCallback onPressed, IconData icon, String label) => primary
      ? FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label))
      : OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text),
        if (canMove && moveNote != null) ...[
          const SizedBox(height: 8),
          Text(moveNote, style: Theme.of(ctx).textTheme.bodySmall),
        ],
        if (!canMove) ...[
          const SizedBox(height: 8),
          Text('Solo se puede copiar (no sos el dueño de todo lo elegido).',
              style: Theme.of(ctx).textTheme.bodySmall),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        if (canMove)
          btn(moveFirst, () => Navigator.pop(ctx, true), Icons.drive_file_move_outline, 'Mover'),
        btn(!moveFirst || !canMove, () => Navigator.pop(ctx, false), Icons.copy, 'Copiar'),
      ],
    ),
  );
}

/// Soltar elementos de Drive (de otro panel, de la misma ventana o desde un link)
/// en la carpeta [destId] de la cuenta [to].
/// Misma cuenta → Mover (marcado). Otra cuenta → Copiar (marcado); Mover = copiar y
/// mandar el original a la papelera.
Future<void> dropDriveItems(BuildContext context, DriveDrag d, Account to, AccountIndex toIdx,
    String destId) async {
  if (!canDropInto(d, to, destId, toIdx)) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('No se puede soltar ahí.')));
    return;
  }
  final items = [
    for (final it in d.items)
      if (!(d.account.email == to.email && (it.parent ?? toIdx.rootId) == destId)) it
  ];
  final same = d.account.email == to.email;
  final destName = destId == toIdx.rootId ? 'Mi unidad' : (toIdx.items[destId]?.name ?? 'la carpeta');
  final canMove = items.every((it) => it.mine);
  final move = await askCopyOrMove(
    context,
    title: same ? 'Soltar en "$destName"' : 'Soltar en ${to.title}',
    text: same
        ? '¿Mover o copiar ${_what(items)} a "$destName"?'
        : '¿Copiar o mover ${_what(items)} de ${d.account.title} a "$destName" de ${to.title}?',
    moveFirst: same,
    canMove: canMove,
    moveNote: same
        ? null
        : 'Mover entre cuentas: se copia y, si todo sale bien, el original va a la papelera de '
            '${d.account.title} (se puede restaurar).',
  );
  if (move == null || !context.mounted) return;
  await transferDriveItems(context, d.account, d.index, items, to, destId, move: move);
}

/// Copia o mueve [items] de [from] a la carpeta [destId] de [to], con progreso.
Future<void> transferDriveItems(BuildContext context, Account from, AccountIndex fromIdx,
    List<DriveItem> items, Account to, String destId,
    {required bool move}) async {
  final same = from.email == to.email;
  if (same && move) {
    await runBatch(context, 'Moviendo', [for (final it in items) (from, it)],
        (a, it) => DriveActions.move(a, it, destId),
        done: 'Movidos');
    return;
  }
  int sizeOf(DriveItem it) =>
      it.isFolder ? 1 + fromIdx.descendants(it.id).where((id) => !(fromIdx.items[id]?.trashed ?? true)).length : 1;
  await runWithReport(context, move ? 'Moviendo' : 'Copiando', (progress) async {
    final r = CopyReport()..total = items.fold<int>(0, (s, it) => s + sizeOf(it));
    progress(r);
    for (final it in items) {
      final base = r.done;
      try {
        if (it.isFolder) {
          final sub = await FolderOps.copyFolder(from, it, to, destParent: destId, move: move,
              progress: (s) {
            r.done = base + s.done;
            progress(r);
          });
          r.failed.addAll(sub.failed);
        } else {
          await DriveActions.copyToAccount(from, it, to, move: move, destParent: destId);
        }
      } on NeedsMorePermission {
        rethrow;
      } catch (_) {
        r.failed.add(it.name);
      }
      r.done = base + sizeOf(it);
      progress(r);
    }
    return r;
  },
      (r) => '${move ? 'Movidos' : 'Copiados'} a ${to.title}: ${items.length} '
          '${items.length == 1 ? 'elemento' : 'elementos'} (${r.total} en total)');
}

/// Ids de Drive que aparecen en un texto (links de drive.google.com / docs.google.com o ids sueltos).
List<String> driveIdsIn(String text) {
  final ids = <String>{};
  final patterns = [
    RegExp(r'/(?:file/d|d|folders|drive/folders)/([A-Za-z0-9_-]{20,})'),
    RegExp(r'[?&]id=([A-Za-z0-9_-]{20,})'),
  ];
  for (final line in text.split(RegExp(r'[\s,;]+'))) {
    final l = line.trim();
    if (l.isEmpty || l.startsWith('#')) continue;
    var found = false;
    for (final p in patterns) {
      for (final m in p.allMatches(l)) {
        ids.add(m.group(1)!);
        found = true;
      }
    }
    if (!found && RegExp(r'^[A-Za-z0-9_-]{25,}$').hasMatch(l)) ids.add(l);
  }
  return ids.toList();
}

/// Busca de qué cuenta conectada es cada id (primero en los índices, después en Drive).
Future<(List<DriveDrag>, List<String>)> resolveDriveIds(List<String> ids, Account prefer) async {
  final byAccount = <String, DriveDrag>{};
  final missing = <String>[];
  final accounts = [
    prefer,
    for (final a in DriveActions.store.accounts)
      if (a.email != prefer.email) a
  ];
  for (final id in ids) {
    Account? owner;
    DriveItem? item;
    // 1) en los índices: preferir la cuenta dueña
    for (final a in accounts) {
      final it = DriveActions.indexes.loaded[a.email]?.items[id];
      if (it == null || it.isVirtual) continue;
      if (item == null || (it.mine && !item.mine)) {
        owner = a;
        item = it;
      }
    }
    // 2) preguntando a Drive con cada cuenta
    if (item == null) {
      for (final a in accounts) {
        try {
          final j = await DriveActions.api(a, 'GET', '/drive/v3/files/$id',
              query: {'fields': fileFields, 'supportsAllDrives': 'true'});
          owner = a;
          item = DriveItem.fromApi(j);
          break;
        } catch (_) {}
      }
    }
    final o = owner;
    final found = item;
    final idx = o == null ? null : DriveActions.indexes.loaded[o.email];
    if (o == null || found == null || idx == null || found.trashed) {
      missing.add(id);
      continue;
    }
    byAccount.putIfAbsent(o.email, () => DriveDrag(o, idx, [])).items.add(found);
  }
  return (byAccount.values.toList(), missing);
}

/// Copiar/mover lo que apuntan unos links de Drive a la carpeta [destId] de [to].
Future<void> dropDriveLinks(BuildContext context, String text, Account to, AccountIndex toIdx,
    String destId) async {
  final messenger = ScaffoldMessenger.of(context);
  final ids = driveIdsIn(text);
  if (ids.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('No hay links de Google Drive en lo que soltaste.')));
    return;
  }
  messenger.showSnackBar(const SnackBar(content: Text('Buscando los archivos en tus cuentas…')));
  final (groups, missing) = await resolveDriveIds(ids, to);
  messenger.hideCurrentSnackBar();
  if (missing.isNotEmpty) {
    messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('${missing.length} de ${ids.length} links no son de ninguna cuenta conectada '
            '(o la cuenta no está indexada).')));
  }
  for (final g in groups) {
    if (!context.mounted) return;
    // misma cuenta: Mover marcado (como en Drive); otra cuenta: Copiar marcado
    await dropDriveItems(context, g, to, toIdx, destId);
  }
}

/// Diálogo para pegar links de Drive (alternativa a arrastrar desde una pestaña de Drive).
Future<void> askDriveLinks(BuildContext context, Account to, AccountIndex toIdx, String destId) async {
  final ctrl = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Copiar desde links de Drive'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Pegá uno o varios links de Google Drive (de cualquiera de tus cuentas '
              'conectadas), uno por línea. En Drive: clic derecho → Compartir → Copiar vínculo.'),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
                border: OutlineInputBorder(), hintText: 'https://drive.google.com/file/d/…'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Seguir')),
      ],
    ),
  );
  if (text == null || text.trim().isEmpty || !context.mounted) return;
  await dropDriveLinks(context, text, to, toIdx, destId);
}
