# DESARROLLO — Multi G-DRIVE Admin Explorer&Analyzer

> Archivo para retomar el trabajo en un chat nuevo.
> Uso: *"Seguimos con Multi G-Drive. Leé `DESARROLLO.md` del repo luchorcompartidos/multigdrive."*
> El detalle (decisiones completas, Google Cloud y secrets, archivos del código, historial completo) está en
> `DESARROLLO-TECNICO.md`: buscar ahí **solo el tema que se va a tocar**.
> Apps con APK: si la fila "Dispositivos viejos" falta o dice "Sin definir", preguntarle al usuario una sola vez y anotar la respuesta.
> Apps con **Sí** en "Dispositivos viejos": al cerrar cada etapa, revisar si lo hecho deja algo nuevo para `plantilla/APK-DISPOSITIVOS-VIEJOS.md` del repo home y, si corresponde, actualizarla y subirla.

---

## 1. Ficha rápida
| Campo | Valor |
|---|---|
| App | Multi G-DRIVE Admin Explorer&Analyzer |
| Repo | luchorcompartidos/multigdrive |
| URL publicada | https://luchorcompartidos.github.io/multigdrive/ (rama `gh-pages`) |
| Tipo | Flutter: Android APK + Windows (.exe instalador y .zip portable) + Web (limitada: acceso ~1 h, índice no persiste) |
| Estado | Prototipo (casi todo verificado solo compilando; faltan pruebas con cuentas reales) |
| Última versión (Release) | v0.3.11 — 2026-12-10 |
| Se conecta con | Google Drive API (y Gmail para "Gmail pesado"), proyecto de Google Cloud `multi-gdrive-admin`; Mi Panel |
| Dispositivos viejos (Android 5/6) | Sin definir (preguntado el 2026-12-09) |

Mi Panel: filas `https://luchorcompartidos.github.io/multigdrive/` y `github-apk:luchorcompartidos/multigdrive`.

## 2. Etapa actual
**E30 — Hoja de detalle cortada en el celular (v0.3.11)**
- Objetivo: que se puedan ver y tocar todos los botones de la hoja de detalle de un archivo/carpeta.
- Hecho: la hoja ahora ocupa como máximo el 85 % de la pantalla y se desplaza (deslizar hacia arriba para ver los botones de abajo:
  Mover a otra cuenta, Subir archivos/carpeta aquí, etc.). Lo mismo en la hoja "Exportar" del analizador.
- En curso: nada; falta probar en los equipos.

## 3. Próximos pasos
1. Probar v0.3.11 en el celular: tocar una carpeta, deslizar la hoja hasta el final y que se vean y respondan todos los botones (también en tablets y PC).
2. Probar v0.3.10: carpeta vacía, carpeta con solo subcarpetas vacías (las dos llevan `_{VACIA}`), subir un archivo a una de ellas y "Actualizar"
   (se les saca el sufijo a ella y a las de arriba); botón Actualizar desde el explorador parado en una cuenta (esa va primero) y el aviso final.
3. Probar v0.3.9 (arrastrar y soltar, dos paneles, links de Drive, Subir archivos/carpeta) en PC, celular y tablets.
4. Definir "Dispositivos viejos" (si la app tiene que andar en las tablets con Android 5/6).
5. Pruebas reales del resto de las funciones (desde E5) y correcciones (mandar capturas).

## 4. Decisiones tomadas
- 2026-11 Abrir carpetas en Android con selector propio de exploradores (no hay forma estándar); archivo "a la vista" solo en Windows — ver `DESARROLLO-TECNICO.md` A.2.
- 2026-12-09 Arrastrar y soltar con `desktop_drop` 0.8.x (la 0.9 choca con `file_picker`/`share_plus` por `cross_file`) — ver A.3.
- 2026-12-09 Desde el sistema siempre **Copiar**; entre paneles de la misma cuenta **Mover**; entre cuentas **Copiar** (Mover = copiar + original a la papelera). Siempre se confirma.
- 2026-12-09 No se puede arrastrar entre dos ventanas/pestañas distintas de la app (límite de Flutter) → "Segundo panel" dentro de la misma ventana.
- 2026-12-10 Carpetas vacías: solo las propias; vacía = sin archivos en todo el árbol; los renombres no van al Historial — ver `DESARROLLO-TECNICO.md` A.4.
- 2026-12-10 Hojas inferiores con muchos botones: `isScrollControlled` + altura máx. 85 % + desplazables (no cortar en celulares).
- 2026-12-10 "Actualizar" ahora reindexa todo (antes solo la cuota); la cuenta activa es la del último panel del explorador usado.
- 2026-12-09 En Android, soltar desde otras apps va apagado (llegan URIs que no se pueden leer); en el .exe los links de Chrome no llegan → pegar links.

## 5. Pendientes / dudas abiertas
- [ ] Probar `explorer /select` en Windows (v0.3.6).
- [ ] Notificaciones con la app cerrada en Windows (tarea programada).
- [ ] Copiar carpetas en "Mover a un disco" para Workspace (hoy usa pasar la propiedad).
- [ ] Reproductor: repo `luchorcompartidos/reproductor`, sobre el núcleo (`NUCLEO.md`).
- [ ] Ver qué entrega una pestaña de Google Drive al arrastrar un archivo (si no trae el link, usar "Copiar desde links de Drive…").

## 6. Datos técnicos clave
- Flutter (un solo código). `android/`, `windows/` y `web/` **no están en el repo**: las genera `flutter create` en GitHub Actions y `tool/patch_platforms.py` les aplica los ajustes.
- Archivos principales: `lib/main.dart`, `lib/explorer.dart`, `lib/actions.dart`, `lib/drive_index.dart`, `lib/accounts.dart` (lista completa en `DESARROLLO-TECNICO.md` C).
- Cómo se publica: `.github/workflows/ci.yml`, en cada push a `main` compila web (→ `gh-pages`), APK y Windows (.exe + .zip). Flutter estable (3.50.1 en la última compilación).
- Releases: según `ESTANDAR-VERSIONES.md` del repo home; `[patch]` / `[minor]` / `[major]` en el commit crea la Release (notas = commits desde la anterior); sin marca: compilación de prueba (`-prueba`); `[skip ci]` no compila. Preferencia: Release Patch salvo que se indique otra cosa.
- Ajustes conocidos: Windows compila con `CL=/D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`; `file_picker` ^10 (la 8 no compila en Android); `flutter_local_notifications` ^19 requiere desugaring; `desktop_drop` ^0.8.4.
- Cómo se prueba: en el entorno de Claude no hay Flutter ni acceso a pub.dev; se verifica con la compilación de GitHub Actions (`gh run list`) y en los equipos.
- Google Cloud, clientes OAuth y secrets: `DESARROLLO-TECNICO.md` B.

## 7. Historial (resumido)
- v0.0.1–v0.0.10 (E0–E4) — factibilidad, panel, indexador, analizador, web con tarjeta de instalación.
- v0.1.0–v0.1.17 (E5–E22) — acciones, carpetas, barra lateral, instalador, duplicados, lotes, índice incremental, sin conexión, Sheets, balanceador, pasar propiedad, notificaciones, historial, auditoría, Gmail, reglas, evolución, espejo.
- v0.2.0–v0.2.3 (E23–E26) — Mi Drive total, subir a la cuenta con más lugar, discos virtuales, unidad de Windows.
- v0.3.0–v0.3.8 (E27) — Equipo ↔ Drive, buscador/filtros, abrir carpeta con el explorador elegido.
- v0.3.9 2026-12-09 — arrastrar y soltar (Windows/web, segundo panel, links de Drive) y Subir archivos/carpetas en cada carpeta.
- v0.3.10 2026-12-10 — carpetas vacías `_{VACIA}` y botón Actualizar (reindexa todas las cuentas, la activa primero).
- v0.3.11 2026-12-10 — hoja de detalle desplazable (en el celular los botones de abajo quedaban cortados).

---
*Al cerrar cada sesión: actualizar secciones 1, 2, 3 y 7 (y el detalle nuevo en `DESARROLLO-TECNICO.md`), y subir el archivo al repo.*
