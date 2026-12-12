# DESARROLLO — Multi G-DRIVE Admin Explorer&Analyzer

> Se carga solo en cada chat (lo importa `CLAUDE.md`). Por eso: **corto**, solo lo vigente.
> Historial: `CHANGELOG.md`. Detalle por tema (decisiones completas, Google Cloud y secrets, archivos del código, historial por entrega): `DESARROLLO-TECNICO.md`, buscar **solo la sección del tema**.
> Lecciones que sirven para otras apps: `plantilla/GUIA-TECNICA.md` del repo home, no acá.

---

## 1. Ficha rápida
| Campo | Valor |
|---|---|
| App | Multi G-DRIVE Admin Explorer&Analyzer |
| Repo | luchorcompartidos/multigdrive |
| URL publicada | https://luchorcompartidos.github.io/multigdrive/ (rama `gh-pages`) |
| Tipo | Flutter: Android APK + Windows (.exe instalador y .zip portable) + Web (limitada: acceso ~1 h, índice no persiste) |
| Estado | Prototipo (casi todo verificado solo compilando; faltan pruebas con cuentas reales) |
| Última versión (Release) | v0.4.0 — 2026-12-12 |
| Se conecta con | Google Drive API (y Gmail para "Gmail pesado"), proyecto de Google Cloud `multi-gdrive-admin`; Mi Panel |
| Dispositivos viejos (Android 5/6) | Sin definir (preguntado el 2026-12-09) |
| Guías del repo home que aplican | `ESTANDAR-VERSIONES.md`; de `GUIA-TECNICA.md`: "Entorno de Claude para probar" (navegador integrado, para la versión web); `APK-DISPOSITIVOS-VIEJOS.md` solo si arriba dice Sí |

Mi Panel: filas `https://luchorcompartidos.github.io/multigdrive/` y `github-apk:luchorcompartidos/multigdrive`.

## 2. Etapa actual
**E32 — Actualización por plataforma (etapa 9 de todas las apps, v0.4.0)**
- Objetivo: con la app abierta, avisar cuando sale una Release; «Actualizar» deja la versión nueva abierta.
- Hecho: `lib/actualizador.dart` (copia de `plantilla/actualizador_flutter.dart`): consulta al abrir, al volver y cada 30 min.
  Windows: instalada con el setup → baja `multigdrive-setup.exe` y lo corre en silencio; portable → baja `multigdrive-windows.zip`
  y reemplaza los archivos; en los dos casos se cierra y se vuelve a abrir. APK: abre `multigdrive.apk`. Web: recarga con `?v=`
  y recarga sola al abrir (8 s sin tocar, una vez por versión). Setup "solo para este usuario" sin pedir administrador.
- Falta: la prueba del usuario (pendiente 1).

## 3. Pendientes (en orden: el primero es la próxima tarea)
1. Probar la actualización (v0.4.0): instalar v0.4.0 con el setup, la portable (.zip) y el APK, y abrir la web; cuando salga
   la próxima Release, ver el aviso en los cuatro y tocar «Actualizar» / «Descargar» / «Recargar» — listo cuando: cada una queda
   en la versión nueva (Windows se cierra y se vuelve a abrir sola). Si la v0.3.x estaba instalada "para todos los usuarios"
   (Archivos de programa), desinstalarla antes de instalar la v0.4.0 con el setup.
2. Probar v0.3.12: "Guardar en…" con un archivo, un Documento de Google, una carpeta con subcarpetas y una selección
   (Windows y Android); en Windows, arrastrar el ícono ⠿ de un archivo y de una carpeta al Explorador (1ra vez descarga,
   2da arrastra) y ver que después el mouse/arrastre interno sigan bien — listo cuando: el usuario confirma o manda capturas.
3. Probar v0.3.10: carpeta vacía, carpeta con solo subcarpetas vacías (las dos llevan `_{VACIA}`), subir un archivo a una de ellas y "Actualizar"
   (se les saca el sufijo a ella y a las de arriba); botón Actualizar desde el explorador parado en una cuenta (esa va primero) y el aviso final — listo cuando: el usuario confirma o manda capturas de lo que falla.
4. Probar v0.3.9 (arrastrar y soltar, dos paneles, links de Drive, Subir archivos/carpeta) en PC, celular y tablets.
5. Probar en las tablets la hoja de detalle desplazable (v0.3.11; en celular y PC ya anduvo).
6. Definir "Dispositivos viejos" (si la app tiene que andar en las tablets con Android 5/6).
7. Pruebas reales del resto de las funciones (desde E5) y correcciones (mandar capturas).
- Dudas abiertas / pendientes sin orden:
  - [ ] Probar `explorer /select` en Windows (v0.3.6).
  - [ ] Notificaciones con la app cerrada en Windows (tarea programada).
  - [ ] Copiar carpetas en "Mover a un disco" para Workspace (hoy usa pasar la propiedad).
  - [ ] Reproductor: repo `luchorcompartidos/reproductor`, sobre el núcleo (`NUCLEO.md`).
  - [ ] Ver qué entrega una pestaña de Google Drive al arrastrar un archivo (si no trae el link, usar "Copiar desde links de Drive…").

## 4. Decisiones vigentes
- 2026-11 Abrir carpetas en Android con selector propio de exploradores (no hay forma estándar); archivo "a la vista" solo en Windows — ver `DESARROLLO-TECNICO.md` A.2.
- 2026-12-09 Arrastrar y soltar con `desktop_drop` 0.8.x (la 0.9 choca con `file_picker`/`share_plus` por `cross_file`) — ver A.3.
- 2026-12-09 Desde el sistema siempre **Copiar**; entre paneles de la misma cuenta **Mover**; entre cuentas **Copiar** (Mover = copiar + original a la papelera). Siempre se confirma.
- 2026-12-09 No se puede arrastrar entre dos ventanas/pestañas distintas de la app (límite de Flutter) → "Segundo panel" dentro de la misma ventana.
- 2026-12-09 En Android, soltar desde otras apps va apagado (llegan URIs que no se pueden leer); en el .exe los links de Chrome no llegan → pegar links.
- 2026-12-10 Carpetas vacías: solo las propias; vacía = sin archivos en todo el árbol; los renombres no van al Historial — ver `DESARROLLO-TECNICO.md` A.4.
- 2026-12-10 Hojas inferiores con muchos botones: `isScrollControlled` + altura máx. 85 % + desplazables (no cortar en celulares).
- 2026-12-10 "Actualizar" ahora reindexa todo (antes solo la cuota); la cuenta activa es la del último panel del explorador usado.
- 2026-12-11 Migrado a la mecánica con `CLAUDE.md` (historial en `CHANGELOG.md`).
- 2026-12-11 Sacar copias al equipo: "Guardar en Windows/Android…" (nunca pisa, agrega " (1)"); arrastrar al Explorador solo
  en Windows con ícono ⠿ y código nativo propio (no `super_drag_and_drop`, que rompe soltar desde el Explorador) — ver A.5.
- 2026-12-12 Actualización por plataforma con `plantilla/actualizador_flutter.dart` (igual que Reproductor): Release con copias
  fijas `multigdrive.apk`, `multigdrive-setup.exe` y `multigdrive-windows.zip`; setup sin la opción "para todos los usuarios"
  (en `%LOCALAPPDATA%\Programs`, mismo AppId); web con `flutter_bootstrap.js` y `main.dart.js` pedidos con `?v=<versión>` y recarga
  sola al abrir (8 s sin tocar, una vez por versión). El aviso viejo (lista de Releases) queda solo para el Changelog.

## 5. Datos técnicos de esta app
- Flutter (un solo código). `android/`, `windows/` y `web/` **no están en el repo**: las genera `flutter create` en GitHub Actions y `tool/patch_platforms.py` les aplica los ajustes.
- Archivos principales: `lib/main.dart`, `lib/explorer.dart`, `lib/actions.dart`, `lib/drive_index.dart`, `lib/accounts.dart` (lista completa en `DESARROLLO-TECNICO.md` C).
- Cómo se publica: `.github/workflows/ci.yml`, en cada push a `main` compila web (→ `gh-pages`), APK y Windows (.exe + .zip). Flutter estable (3.50.1 en la última compilación).
- Releases: según `ESTANDAR-VERSIONES.md` del repo home; `[patch]` / `[minor]` / `[major]` en el commit crea la Release (notas = commits desde la anterior); sin marca: compilación de prueba (`-prueba`); `[skip ci]` no compila; `[skip release]` solo documentos. Preferencia: Release Patch salvo que se indique otra cosa.
- Ajustes conocidos: Windows compila con `CL=/D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`; `file_picker` ^10 (la 8 no compila en Android); `flutter_local_notifications` ^19 requiere desugaring; `desktop_drop` ^0.8.4.
- Cómo se prueba: en el entorno de Claude no hay Flutter ni acceso a pub.dev; se verifica con la compilación de GitHub Actions (`gh run list`) y en los equipos.
- Google Cloud, clientes OAuth y secrets: `DESARROLLO-TECNICO.md` B.
