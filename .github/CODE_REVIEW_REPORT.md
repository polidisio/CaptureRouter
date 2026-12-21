# Code Review Report: CaptureRouter
Generated: 2026-12-22T00:13:41.238981

He revisado los 16 archivos Swift del proyecto (todo el código fuente), `project.yml`, `Info.plist` y entitlements. Verifiqué empíricamente la semántica de `Namer.withTimeout` (confirmada correcta en ambos caminos) y revisé los tests.

# Revisión de código — CaptureRouter

**Veredicto general:** el código está bien estructurado y las invariantes críticas del proyecto ("nunca borrar", "reintentar pendientes", "sin red") se respetan. No hay vulnerabilidades de seguridad graves ni pérdida de datos de capturas. Los problemas son de robustez ante cambios del usuario (renombrar carpetas), rendimiento del sondeo y manejo silencioso de errores.

---

## 1. CRITICAL (must fix)

Ninguno. No he encontrado pérdida de capturas, sobrescritura de archivos ni salida de datos del sandbox. `Mover.move` usa `moveItem` (falla, no sobrescribe) y `uniqueURL` garantiza unicidad; `moveItem` nunca borra el original si falla.

---

## 2. HIGH (should fix)

### H1. Los destinos se guardan como *ruta de texto*, no como URL resuelta del bookmark
`CaptureRouter/Models/Models.swift:8` · `CaptureRouter/App/AppModel.swift:93` · `CaptureRouter/Core/Mover.swift:19`

`Destination.url` se reconstruye con `URL(fileURLWithPath: path)`. El bookmark solo se usa para *mantener* el acceso (`AppModel.swift:90`), pero **la escritura usa la ruta obsoleta**. Si el usuario renombra o mueve la carpeta destino en Finder, la app sigue teniendo permiso (el bookmark resuelve bien) pero `Mover.move` escribe en una ruta que ya no existe → error permanente, la captura queda pendiente para siempre y se reintenta cada 30 s.

Además el mismo problema rompe `isInsideDestination` (`AppModel.swift:186`), el `excluded` del finder (`AppModel.swift:93`) y la detección de solapes, que comparan rutas obsoletas.

**Fix:** resolver el bookmark en cada uso y usar la URL resuelta (igual que ya se hace con las carpetas vigiladas, que sí sobreviven a un renombrado):
```swift
var resolvedURL: URL { (try? URL(resolvingBookmarkData: bookmark, ...)) ?? url }
```
y usar `resolvedURL` en `Mover.move`, `excluded`, `isInsideDestination` y `FolderOverlap`.

### H2. `removeWatched` no quita la carpeta que realmente se está vigilando
`CaptureRouter/App/AppModel.swift:132-137`

El finder guarda la URL *resuelta* del bookmark; `settings.watched` guarda la ruta original. Si la carpeta vigilada se renombró, `finder?.remove(dir)` busca una ruta que no existe → el finder sigue vigilando la carpeta renombrada mientras la UI ya no la muestra. El usuario no puede dejar de vigilarla.

**Fix:** eliminar por identificador/URL resuelta, o resolver el bookmark en `removeWatched` antes de comparar.

### H3. `startAccessingSecurityScopedResource` se llama sin `stopAccessing` (contadores sin balancear)
`CaptureRouter/Core/Bookmarks.swift:13` · `CaptureRouter/App/AppModel.swift:121, 145, 157` · `AppModel.swift:162-166`

Cada alta de carpeta y cada `Bookmarks.resolve` incrementa el contador de acceso con ámbito de seguridad, y nunca se libera: ni al quitar un destino (`removeDestination` no detiene el acceso → la app conserva permiso de escritura sobre una carpeta que el usuario ya no quiere usar), ni al resolver los mismos bookmarks dos veces. macOS limita el número de accesos abiertos sin cerrar.

**Fix:** guardar las URL resueltas en el modelo y llamar a `stopAccessingSecurityScopedResource()` en `removeWatched`/`removeDestination`/`changeDestinationFolder`.

### H4. Movimiento entre volúmenes distintos falla para siempre
`CaptureRouter/Core/Mover.swift:26`

`FileManager.moveItem` no es fiable entre volúmenes (USB, NAS, otra partición): lanza error y la captura queda pendiente indefinidamente con un error en la barra de menús que el usuario probablemente no ve.

**Fix:** hacer fallback a *copiar + borrar origen* (mantiene la invariante "nunca se pierde": si la copia falla, el original sigue en su sitio) y loguear el motivo.

---

## 3. MEDIUM (consider fixing)

### M1. Cada cambio de ajustes (incluida cada tecla en un `TextField`) reescribe `settings.json` y dispara reintentos
`CaptureRouter/App/AppModel.swift:10` (`didSet { save(); finder?.retryDeferred() }`) · `SettingsView.swift:38, 68`

El `didSet` salta con cualquier mutación anidada de `settings` (editar el nombre de un destino, el texto de una regla). Cada pulsación de teclado → `JSONEncoder` + escritura atómica en el hilo principal, y `retryDeferred()` limpia todos los `retryAt`, lo que obliga a reprocesar **todas** las capturas pendientes (OCR + IA) en medio de la edición.

**Fix:** no usar `didSet` para persistir; usar un observador de `@Observable` con *debounce*, y separar "cambio de configuración relevante" (pausa, destinos, reglas) de "cambio cosmético" (nombres).

### M2. Errores de persistencia silenciosos
`CaptureRouter/App/AppModel.swift:80` y `:36` (`try? data.write(...)`)

Si el disco está lleno o no hay permisos, se pierde la configuración (destinos, reglas, Vigiladas) **sin ningún aviso**: la app sigue funcionando con la configuración en memoria y al reiniciar vuelve al estado inicial.

**Fix:** loguear con `Logger` y/o exponer el error en `lastError`.

### M3. Sondeo: los ficheros que *no* son capturas se vuelven a sondear cada 2 s para siempre
`CaptureRouter/Core/CaptureFinder.swift:120-126`

`isCapture` se llama (con `getxattr`) sobre todo fichero no visto. Los ficheros que no son capturas nunca entran en `seen`, así que se vuelven a comprobar en cada tick: en una carpeta "Descargas" con 500 PNG son ~250 `getxattr`/s, indefinidamente.

**Fix:** mantener un conjunto `probed` de rutas ya comprobadas y descartadas.

### M4. `changeDestinationFolder` falla en silencio
`CaptureRouter/App/AppModel.swift:152-160`

Si `Bookmarks.make` falla, el `guard ... else { return }` no avisa al usuario: la UI sigue mostrando la carpeta antigua y el mensaje "Cambiar…" parece no hacer nada.

**Fix:** `lastError = ...` y mensaje de aviso, como en `addDestination`.

### M5. La app que genera la captura se deduce del nombre de la *app en primer plano*, no de la captura
`CaptureRouter/Core/AppTracker.swift:20-24` · `CaptureRouter/App/AppModel.swift:205`

`tracker.name` es la última app activada, pero el sondeo es de 2 s y el procesamiento puede tardar: si el usuario cambia de app entre la captura y el procesamiento, la captura se atribuye a la app equivocada. Además solo se excluye `com.apple.screencaptureui`; si macOS 26 usa otro bundle id para la UI de captura, la app de captura acabaría nombrando el fichero.

**Fix:** excluir cualquier bundle id de captura de pantalla (`com.apple.screencapture*`) y, mejor, guardar la app activa en el momento de la detección.

### M6. El nombre de la appInstallada puede no coincidir con `localizedName`
`CaptureRouter/Core/InstalledApps.swift:13` · `CaptureRouter/Core/Router.swift:12`

El menú de apps ofrece `FileManager.displayName`, pero eltracker usa `NSRunningApplication.localizedName`; no siempre coinciden (apps con nombre de visualización propio). La regla de tipo "App" compararía por igualdad exacta y **nunca dispararía**, sin aviso.

**Fix:** guardar el bundle id junto al nombre en el selector de apps y hacer la regla por bundle id; o relaxing la comparación a `contains`.

### M7. `InstalledApps.list()` se ejecuta en el hilo principal cada vez que se abre Ajustes
`CaptureRouter/App/SettingsView.swift:57`

Recorre `/Applications`, `/System/Applications` y el subnivel de suites: decenas de `contentsOfDirectory` y `displayName` sincrónicos en el hilo principal al abrir la pestaña "Reglas".

**Fix:** calcularlo una vez y cachearlo, o en una tarea de fondo.

### M8. OCR siempre, aunque no haya ninguna regla de texto
`CaptureRouter/App/AppModel.swift:204`

El OCR de una captura de pantalla completa se ejecuta siempre, incluso si no hay ninguna regla `.keyword` y el modelo local no está disponible (el `heuristicSlug` es lo único que lo usaría). En la práctica es el paso más lento del pipeline.

**Fix:** si no hay reglas de texto y el modelo no está disponible, usar el nombre de la app + fecha sin OCR (o hacer el OCR perezoso, solo si hace falta).

---

## 4. MINOR (nice to have)

- **`Namer.swift:9`** — el campo del `@Generable` se llama `titulo`; el modelo puede usar ese nombre como pista y devolver "titulo" como título. Renombrar a `title` (la instrucción ya va en inglés).
- **`Namer.swift:53-58`** — `String(describing: reason)` da un enum en inglés dentro de la UI localizada. Usar un mensaje propio por `reason`.
- **`Namer.swift:98`** — se crea un `LanguageModelSession` nuevo por captura (se pierde contexto entre capturas y se re-lista el modelo en memoria). Reutilizar una sesión.
- **`AppModel.swift:174-183`** — `waitStable` considera estable un fichero tras 500 ms sin cambios; una grabación con una pausa en la escritura puede moverse truncada. Aumentar la ventana o exigir N lecturas estables.
- **`CaptureFinder.swift:24, 121`** — `retryAt` y `seen` crecen sin límite (las entradas de ficheros borrados nunca se purgan). Impacto menor, pero conviene purgarlos en `scan()`.
- **`CaptureFinder.swift:88`** — `remove()` limpia `status[dir.path]`, pero `watchStatus` en la UI se reconstruye desde cero en el siguiente `scan()`; el estado puede parpadear.
- **`AppModel.swift:109-113`** — `reject()` muestra un `NSAlert` modal bloqueante desde una acción de SwiftUI; en un menú de barra es heavy. Preferir un estado de error en línea (ya existe `lastError`).
- **`AppModel.swift:121, 145`** — `_ = dir.startAccessingSecurityScopedResource()` sobre la URL del panel: el resultado se descarta; si falla, la app sigue y falla más tarde. Propagar el fallo.
- **`AppModel.swift:186`** — `isInsideDestination` no resuelve symlinks, a diferencia de `FolderOverlap.normalized`; conviene unificar ambos.
- **`Mover.swift:10`** — `fileExists` sigue symlinks: un symlink roto en la ruta destino hace que `moveItem` falle y la captura entre en bucle de reintento. Usar `resolvingSymlinks`/`lstat` o comprobar con `FileManager.attributesOfItem`.
- **`AppModel.swift:140`** — `addDestination` no evita duplicar la misma carpeta dos veces.
- **`AppModel.swift:237`** — `SMAppService.register()/unregister()` con `try?`: si falla (p. ej. app no en /Applications), el toggle vuelve a su valor original sin explicación. Mostrar el error.

---

## Tests

La suite cubre bien lo importante (reintentos, pausa, baseline, colisiones, solapes, pendientes que sobreviven a un reinicio). **Faltan tests para los hallazgos H1/H2** (carpeta renombrada: destino y vigilada) y para `Mover.move` entre volúmenes / con ruta obsoleta, que son justo los caminos que fallan. Recomiendo añadir un test de regresión para H1 antes de tocar el código.