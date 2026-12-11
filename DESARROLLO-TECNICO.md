# DESARROLLO-TECNICO — Multi G-DRIVE Admin Explorer&Analyzer

Detalle que no hace falta leer en cada chat. Buscar acá **solo el tema que se va a tocar**
(el resumen está en `DESARROLLO.md`).

- A. Decisiones y límites (completo)
- B. Google Cloud y secrets
- C. Archivos del código
- D. Historial completo de entregas

---

## A. Decisiones y límites (completo)

### A.1 Generales
- Los archivos "compartidos conmigo" no ocupan espacio propio y no están bajo control del usuario: en Equipo ↔ Drive van ocultos por defecto.
- Google Fotos no se puede analizar (Google no expone la biblioteca a otras apps) → app aparte **FotosCompare**.
- Los Documentos de Google no tienen huella (MD5) ni ocupan cuota.
- Un archivo no se reparte entre cuentas (Mi Drive total / discos).
- Límite de 10 sesiones de Google por navegador: tras conectar una cuenta se puede cerrar su sesión en el navegador.
- La marca "sin conexión" de la app oficial de Drive no es legible: la app tiene su propia sección Sin conexión.
- Sin probar aún con cuentas reales: la mayoría de las funciones desde E5 (solo se verificó la compilación).

### A.2 Abrir una carpeta del equipo en un explorador (Android, v0.3.4–v0.3.8)
Android no tiene una forma estándar de abrir una carpeta en un explorador. La app arma su propio selector "Abrir la carpeta con…":
primero las apps que declaran abrir carpetas (`resource/folder`, `inode/directory`, `vnd.android.document/directory`, `file://`),
luego exploradores conocidos (Solid Explorer, MiXplorer…) a los que se les pasa la carpeta, y como "alternativa"
su visor genérico. Se descartan las apps que aceptan cualquier archivo (`*/*`), que eran las que abrían el archivo en vez de la carpeta.
- Probado (v0.3.4): Solid Explorer y MiXplorer abren la carpeta. Files de Google no acepta abrir una carpeta (va a su inicio):
  se quitó de la lista (v0.3.5); en su lugar queda "Archivos del sistema (Android)" (DocumentsUI), que sí la abre.
- Archivo a la vista (v0.3.6): Windows abre con `explorer /select,` (archivo seleccionado). En Android no hay forma estándar
  de marcar, desplazar hasta el archivo ni iniciar la búsqueda del explorador (solo con un servicio de accesibilidad: descartado
  por invasivo y frágil). Se copia el NOMBRE del archivo para pegarlo en la lupa, y para Solid Explorer/MiXplorer hay una opción
  "(marcar archivo, prueba)" que les pasa el archivo como carpeta más extras (`org.openintents.extra.ABSOLUTE_PATH`, `selected_file`, `select`).
  Si no hay archivo de referencia se copia la ruta de la carpeta.
- Resultado de la prueba (v0.3.6) y ajuste (v0.3.7): Solid Explorer no marca nada → se quitó su opción de prueba (`sinPrueba`).
  En otras apps la prueba hace otra cosa útil y se renombró (`_pruebas` en `device_compare.dart`):
  Amaze "(Abrir Archivo con...)" abre "Abrir con…"; Gestor de Archivos + "(Reproducir Audio en Carpeta)" abre la carpeta y
  reproduce el audio; X-plore "(Abrir Archivo en carpeta, con...)" abre "Abrir con…" con la carpeta detrás.
  MiXplorer no mostraba la prueba (solo se ofrecía a ciertos paquetes): desde v0.3.7 se ofrece a todo explorador salvo los del sistema y Solid.
  "Archivos del sistema (Android)" abre la carpeta: confirmado.
- v0.3.8: MiXplorer "(Abrir Archivo en carpeta, con...)" (igual que X-plore); XAPK Installer "(Abrir Archivo en la app)": solo
  instala APK/XAPK, con audio u otros archivos da error (no hay acción mejor posible en esa app, se dejó con descripción clara);
  "Creador de atajos" no se ofrece (`_noOfrecer`, por nombre). Los textos por app se buscan por paquete o, si no, por nombre.
  Elección recordada: clave `mgd_explorador_carpetas`.

### A.3 Arrastrar y soltar, y Subir archivos/carpetas (v0.3.9)
Qué se puede soltar en un panel del explorador (va a la **carpeta abierta** en ese panel; en las filas de carpetas y en la ruta
de arriba también se puede soltar lo que viene de otro panel):

| Origen | Plataforma | Acción |
| --- | --- | --- |
| Explorador de Windows / escritorio (archivos y carpetas, con subcarpetas) | .exe y web | **Copiar** (se suben; los originales quedan). Pide confirmación con cantidad y tamaño. |
| Otro panel de la app ("Segundo panel", botón ▯▯ arriba) o una fila del mismo panel | todas | Misma cuenta: **Mover** marcado (Copiar disponible). Otra cuenta: **Copiar** marcado; Mover = copiar y mandar el original a la papelera. Si algo no es del usuario, solo Copiar. |
| Link de Google Drive soltado desde una pestaña del navegador | solo web | Se busca de qué cuenta conectada es (índice y, si no, la API); después igual que entre paneles. |
| Links de Drive pegados (menú Subir → "Copiar desde links de Drive…") | todas | Igual que el anterior. Alternativa para el .exe y Android. |

Decisiones:
- Biblioteca `desktop_drop` **0.8.x** (no la 0.9): la 0.9 exige `cross_file` 0.4 y choca con `file_picker` ^10 y `share_plus` ^10 (usan 0.3).
  La 0.8.4 ya trae el arreglo de Kotlin para AGP 8/9. CI usa Flutter estable 3.50.1.
- En Windows `desktop_drop` 0.8 solo entrega rutas de archivos (CF_HDROP): un link arrastrado desde Chrome no llega → se ofrece pegar links.
- En la web el plugin no maneja texto (falla con `webkitGetAsEntry()` nulo): la app escucha aparte el `drop` de la ventana y lee
  `text/uri-list` / `text/plain` (`local_files_web.dart`, `listenLinkDrops`), y lo manda al panel que está bajo el puntero.
- Android: el plugin entrega URIs `content://` y suelta el permiso enseguida (no se pueden leer) → soltar desde el sistema va **apagado**
  en Android (`canDropFromSystem`). Arrastrar entre paneles sí anda; con el dedo el arrastre empieza moviendo hacia el costado
  (`affinity: Axis.horizontal`), así arriba/abajo sigue desplazando la lista.
- Arrastrar entre **dos ventanas o pestañas distintas** de la app no es posible (Flutter no arrastra hacia afuera de su ventana):
  por eso el "Segundo panel" dentro de la misma ventana (se muestra con pantalla de 600 px o más).
- `DropTarget` se apaga cuando la pantalla no es la de arriba (`ModalRoute.isCurrent`), porque si no recibe lo que se suelta en otra pantalla.
- Subir: menú "Subir" (ícono ⇧) de la carpeta abierta y "Subir archivos/carpeta aquí" en la hoja de detalle de cada carpeta.
  Archivos con el selector del sistema (`file_picker`, lectura por stream). Carpeta: Windows/Android `getDirectoryPath` + recorrido
  con `dart:io` (Android pide permiso de almacenamiento, igual que Equipo ↔ Drive); web `<input webkitdirectory>` con lectura por pedazos de 4 MB.
  Se recrean las subcarpetas (también las vacías) con `ensureFolderPath` y se sube con la subida reanudable de `upload.dart`.
  Antes de subir se avisa si la cuenta puede no tener lugar.
- Código: `lib/drag_drop.dart` (copiar/mover entre cuentas o carpetas, links), `lib/local_upload.dart` (subir lo elegido o soltado),
  `lib/local_files/` (parte de Windows/Android y parte web), `lib/explorer.dart` (`ExplorerPane`, segundo panel).
  `DriveActions.copyToAccount` ahora acepta carpeta destino (`destParent`) y la misma cuenta (`copyFile`).

### A.4 Carpetas vacías `_{VACIA}` y botón "Actualizar" (v0.3.10)
- Regla (pedida por el usuario): una carpeta está **vacía** si no tiene **ningún archivo en todo su árbol**
  (aunque tenga subcarpetas, si todas están vacías). Vacía y sin sufijo → se renombra agregando `_{VACIA}`.
  Con el sufijo y con al menos un archivo en algún nivel → se le saca el sufijo (se conserva el resto del nombre).
  Una carpeta que solo tiene subcarpetas vacías **conserva** el sufijo.
- Se usa `DriveItem.files` (archivos a cualquier nivel, ya calculado en `_sum`). Cuentan como archivo los Documentos de Google,
  los accesos directos y los archivos ajenos dentro de la carpeta; lo que está en la papelera no cuenta.
- Solo carpetas **propias** (`ownedByMe`), fuera de la papelera; nunca "Mi unidad" ni las ubicaciones virtuales.
  Las carpetas compartidas de otros dueños no se tocan. Si quitar el sufijo dejaría el nombre vacío, no se renombra.
- Cuándo corre (`_markEmpty` en `main.dart` → `EmptyFolders.apply` en `actions.dart`): al indexar (también al **agregar una cuenta**,
  que ahora se indexa sola), al "Actualizar índice" (también el automático al abrir la app), en "Reindexar todo" y en "Actualizar".
  No corre tras mover/copiar/subir dentro del explorador (eso no reindexa): se corrige en la próxima actualización.
- Renombra de a 8 en paralelo con `PATCH files/{id}`; los errores se cuentan ("sin poder renombrar") y no frenan.
  **No** se anota en el Historial (serían cientos de entradas); los renombres aparecen como cambios en la próxima actualización incremental.
- Botón **"Actualizar"** (⟳) en el panel principal y en la barra del explorador: reindexa **por completo** (y renueva la cuota)
  primero la cuenta activa (`activeAccountEmail`, la del último panel del explorador tocado/abierto) y después las demás en orden;
  al final marca las carpetas vacías de cada una y muestra un aviso de 3 s "Se reindexaron TODAS las cuentas"
  (o cuáles fallaron, y cuántas carpetas se marcaron/desmarcaron). Antes ese botón solo renovaba la cuota.
- El explorador ahora toma siempre el índice vigente (`DriveActions.indexes.loaded`), así que un reindexado completo
  con el explorador abierto se ve sin cerrarlo.

### A.5 "Guardar en Windows/Android" y arrastrar al Explorador (v0.3.12)
- **Guardar en…** (hoja de detalle y barra de selección; no en la web): elige una carpeta del equipo
  (`file_picker`) y descarga ahí copias de archivos y carpetas (con subcarpetas, también las vacías).
  Documentos de Google → Word/Excel/PowerPoint (PDF los dibujos); formularios, atajos, etc. se saltean y se avisa.
  Nunca pisa: si ya existe, agrega " (1)". En Android usa el permiso de todos los archivos (como Subir).
- **Arrastrar al Explorador** (solo .exe de Windows): ícono ⠿ al final de cada fila (fuera del arrastre interno,
  que sigue igual). Windows necesita archivos reales al empezar el arrastre, así que el **primer** arrastre los
  descarga a `%TEMP%\mgd_arrastrar` con progreso y avisa "volvé a arrastrar"; el segundo ya arrastra (Copiar).
  Si hay selección y la fila está seleccionada, lleva toda la selección. Más de 2 GB: pide confirmar.
- Código nativo propio (no paquete): `tool/windows/drag_out.cpp` (canal `mgd/arrastrar`, `SHDoDragDrop` con el
  objeto de datos del Shell). `patch_platforms.py windows` lo copia a `windows/runner/` y lo registra.
  Se descartó `super_drag_and_drop`: al arrastrar registra su propio destino de soltar en la ventana y anula el de
  `desktop_drop` (soltar desde el Explorador dejaría de andar); además suma Rust a la compilación.
- Si lo preparado se suelta sobre la misma app, se ignora (no se vuelve a subir).
- Android: arrastrar hacia otra app no se hizo (en Android se usa "Guardar en Android").

## B. Google Cloud y secrets
Proyecto `multi-gdrive-admin` · Google Auth Platform · **Producción sin verificar** (aviso "Google no verificó esta app").

| Cliente | Uso | Configuración |
| --- | --- | --- |
| MGD Web (`…ac53pi41embhn1k8e004dnr99m20fqao…`) | Web y Android | Origen `https://luchorcompartidos.github.io` · Redirección `…/multigdrive/` (y `…/reproductor/`) |
| MGD Windows (`…2j5f3pa1gb4ajf4v5g6965pjekt2qk5a…`) | Windows | App de escritorio |

Permisos en "Acceso a los datos": `drive` (y `drive.metadata.readonly` del inicio) · `gmail.modify` (solo para Gmail pesado, se pide por cuenta).

Secrets del repo: `DESKTOP_CLIENT_SECRET`, `WEB_CLIENT_SECRET`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`
(misma firma que Notas). GitHub no permite leerlos: los valores salen de los JSON de Google y de la clave de Notas.

Guía de Google Cloud: doc "Guía Google Cloud — Multi G-DRIVE Admin (E0)".

## C. Archivos del código
| Archivo | Qué hace |
| --- | --- |
| `lib/config.dart` | IDs de cliente OAuth, scopes, versión (`APP_VERSION` por `--dart-define`) |
| `lib/auth/` | Inicio de sesión: Windows (127.0.0.1 + PKCE, cliente Escritorio), Android (cliente Web → página web → `com.luchorcompartidos.multigdrive://oauth`), web (token implícito) |
| `lib/accounts.dart` | Cuentas, tokens en almacenamiento seguro, renovación, cuota (`about.get`) |
| `lib/drive_index.dart`, `lib/index_storage/` | Índice por cuenta (gzip en el equipo), árbol, tamaños por carpeta, actualización por Changes API |
| `lib/actions.dart` | Papelera, restaurar, vaciar, mover, renombrar, crear carpeta, copiar/mover entre cuentas (con carpeta destino), pasar la propiedad, Sheets, lotes con progreso; carpetas vacías `_{VACIA}` (`EmptyFolders`); cuenta activa y "Actualizar" (`activeAccountEmail`, `reindexAllAccounts`) |
| `lib/main.dart` | Panel principal, menú ⋮, ajustes; indexar/actualizar + marcar carpetas vacías; "Actualizar" (`_reindexAll`) |
| `lib/side_tree.dart` | Barra lateral (árbol de cuentas) |
| `lib/explorer.dart` | Explorador por cuenta (`ExplorerPage` con uno o dos `ExplorerPane`), arrastrar y soltar, menú Subir, búsqueda global, hoja de detalle |
| `lib/save_local.dart`, `tool/windows/drag_out.*` | "Guardar en Windows/Android" y arrastrar al Explorador de Windows (canal `mgd/arrastrar`) |
| `lib/drag_drop.dart` | Soltar elementos de Drive (entre paneles o desde links): Copiar/Mover según el caso |
| `lib/local_upload.dart`, `lib/local_files/` | Subir archivos/carpetas del equipo (elegidos o soltados) |
| `lib/analyzer.dart`, `lib/cleanup.dart` | Analizador (pesados, duplicados, tipos, viejos, papelera) y limpieza de duplicados |
| `lib/balancer.dart` | Balanceador de espacio entre cuentas |
| `lib/unified.dart`, `lib/upload.dart`, `lib/disks.dart` | Mi Drive total, subir archivos (subida reanudable), discos virtuales |
| `lib/rclone.dart` | Unidad de Windows (rclone + WinFsp) |
| `lib/device_compare.dart` | Equipo (Android/Windows) ↔ Drive: comparación, buscador, filtros, orden, abrir carpeta |
| `lib/offline.dart`, `lib/offline_storage/` | Archivos sin conexión |
| `lib/history.dart` | Historial y deshacer |
| `lib/audit.dart` | Auditoría de compartidos |
| `lib/gmail.dart` | Gmail pesado |
| `lib/rules.dart` | Reglas automáticas |
| `lib/evolution.dart` | Evolución del uso (foto diaria) |
| `lib/background.dart` | Revisión diaria con la app cerrada (Android, workmanager + notificaciones) |
| `lib/updates.dart` | Aviso de versión nueva y Changelog desde Releases |
| `tool/patch_platforms.py` | Permisos Android, intent de vuelta OAuth, MainActivity (selector de exploradores para abrir carpetas), `<queries>` de exploradores, firma, desugaring, web |
| `installer/multigdrive.iss` | Instalador de Windows (Inno Setup) |
| `NUCLEO.md` | Qué partes reutilizar en otras apps (Reproductor) |

## D. Historial completo de entregas
| Entrega | Versión | Contenido |
| --- | --- | --- |
| E0 | v0.0.1–v0.0.5 | Factibilidad: Google Cloud, conexión multicuenta (Android vía página web) |
| E1 | v0.0.6–v0.0.7 | Panel: firma fija, tokens seguros, barra por tipo, apodo/color, orden, alerta de % |
| E2 | v0.0.8 | Indexador, explorador con tamaño por carpeta, búsqueda global |
| E3 (MVP) | v0.0.9 | Analizador + exportar CSV |
| E4 | v0.0.10 | Web con tarjeta para instalar la app; Mi Panel |
| E5 | v0.1.0 | Acciones: papelera, restaurar, vaciar, mover, copiar/mover entre cuentas |
| E6 | v0.1.1 | Carpetas: copiar/mover entre cuentas, duplicar, renombrar, crear |
| E7 | v0.1.2 | Barra lateral |
| E8 | v0.1.3 | Instalador de Windows |
| E9 | v0.1.4 | Limpieza de duplicados |
| E10 | v0.1.5 | Selección múltiple y lotes; vaciar todas las papeleras |
| E11 | v0.1.6 | Índice incremental |
| E13 | v0.1.7 | Sin conexión |
| E12 | v0.1.8 | Exportar a Sheets, aviso de cuota, `NUCLEO.md` |
| E14 | v0.1.9 | Balanceador de espacio |
| E16 | v0.1.10 | Mover sin duplicar (pasar la propiedad entre cuentas personales) |
| E15 | v0.1.11 | Notificaciones con la app cerrada (Android) |
| E17 | v0.1.12 | Historial y deshacer |
| E18 | v0.1.13 | Auditoría de compartidos |
| E19 | v0.1.14 | Gmail pesado |
| E20 | v0.1.15 | Reglas automáticas |
| E21 | v0.1.16 | Evolución del uso |
| E22 | v0.1.17 | Espejo / respaldo |
| E23 | v0.2.0 | Mi Drive total |
| E24 | v0.2.1 | Subir archivos (cuenta con más lugar) |
| E25 | v0.2.2 | Discos virtuales |
| E26 | v0.2.3 | Unidad de Windows (rclone) |
| E27 | v0.3.0–v0.3.3 | Equipo ↔ Drive: niveles Exacto/Idéntico/Parecido, copiar rutas y links, abrir carpetas, compartidos conmigo opcionales con dueño |
| E27 (mejora) | v0.3.4–v0.3.8 | Equipo ↔ Drive: buscador, filtros (tipo, cuenta, carpeta, tamaño, copias) y orden; abrir la carpeta eligiendo el explorador (con "Recordar"); sin Files de Google; archivo a la vista |
| E28 | v0.3.9 | Arrastrar y soltar (Windows/web → Copiar; segundo panel → Mover/Copiar; links de Drive) y Subir archivos/carpetas en cada carpeta |
| E29 | v0.3.10 | Carpetas vacías con sufijo `_{VACIA}` (se agrega/saca al indexar, actualizar o reindexar; también al agregar cuenta) y botón "Actualizar" que reindexa todas las cuentas (la activa primero) con aviso final |
| E30 | v0.3.11 | Hoja de detalle de archivo/carpeta (y la de exportar del analizador) con altura máxima del 85 % y desplazable: en el celular los botones de abajo quedaban cortados |
| E31 | v0.3.12 | "Guardar en Windows/Android…" (copia archivos/carpetas a una carpeta del equipo) y arrastrar con el ícono ⠿ al Explorador de Windows |

Plan visual: Whiteboard "Multi G-DRIVE Admin Explorer&Analyzer — MVP y Entregables".
