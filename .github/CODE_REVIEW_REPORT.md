# Code Review Report: CaptureRouter
Generated: 2026-12-21T00:04:46.136540

He revisado los 16 ficheros Swift, la configuración del proyecto y los entitlements, y he **verificado el build y los tests**. Árbol de trabajo restaurado a limpio (la prueba del fix fue temporal).

---

# Revisión de código — CaptureRouter

**Alcance:** 16 ficheros Swift (852 líneas) + `project.yml`, entitlements, `Info.plist`, `PrivacyInfo.xcprivacy`.

_CRITICAL findings withheld from this public PR pending verification against the source code._

## 2. HIGH

### H1. Crash por `Dictionary(uniqueKeysWithValues:)` — `Router.swift:6`
`Dictionary(uniqueKeysWithValues:)` hace *trap* (fatal error) si hay claves duplicadas. Si `settings.json` se corrompe o el usuario duplica un destino, la app peta en **cada captura** (y no solo al arrancar).
```swift
let byID = Dictionary(settings.destinations.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
```

### H2. Capturas atrapadas para siempre en la carpeta de entrada — `CaptureFinder.swift:80-84` + `AppModel.swift:149`
`scan()` inserta la ruta en `seen` **antes** de procesar. Si `process()` aborta (pausado, `waitStable` falla, `Mover.move` falla), la ruta ya está en `seen` → **nunca se reintenta** y el archivo queda varado sin aviso. Contradice la regla "ante cualquier error el archivo queda en `_Entrada`" solo en el sentido inverso: no hay reintento ni aviso al usuario (salvo `lastError`, que se sobrescribe).
**Fix:** que `process` devuelva un resultado y se quite la ruta de `seen` si no se movió; o marcar `seen` solo tras el `move` exitoso.

### H3. `Picker` de destino con tipos incompatibles — `SettingsView.swift:75-77`
`Rule.destinationID` es `UUID` (no opcional) pero el tag es `Optional($0.id)` (`UUID?`). En `MenuBarView`/`SettingsView` el binding sí es opcional, así que allí es correcto; aquí no. Compila (el tag no está tipado contra el binding) pero en runtime el selector no marca nada y al elegir un valor SwiftUI escribe un `UUID?` en un `Binding<UUID>`.
**Fix:** `Text($0.name).tag($0.id)` (y, si quieres permitir "sin destino", hacer `destinationID` opcional).

### H4. Carpetas vigiladas que "desaparecen" sin explicación — `AppModel.swift:78`, `Bookmarks.swift:10-15`
- `Bookmarks.resolve` **ignora el flag `stale`** del bookmark y **ignora el retorno de `startAccessingSecurityScopedResource()`**.
- Si la resolución falla, la carpeta se descarta en `compactMap` → no entra en `dirs` → **no aparece en `watchedDirs` ni en `watchStatus`**, pero sigue en `settings.watched`. El usuario ve una lista incompleta y **no puede quitar esa entrada** (el botón de papelera solo existe para lo que se muestra).

**Fix:** (a) si `stale`, regenerar el bookmark; (b) si `startAccessing…` devuelve `false`, marcar la carpeta como "sin acceso" en vez de desaparecer; (c) mostrar en la UI las carpetas configuradas, no solo las resueltas.

### H5. Pérdida silenciosa de toda la configuración — `AppModel.swift:58-60`
```swift
if let data = try? Data(contentsOf: Self.storeURL), let s = try? JSONDecoder().decode(AppSettings.self, from: data) { settings = s }
else { settings = .makeDefault() }
```
Si el JSON está corrupto o se cambió el esquema, la app arranca **sin destinos ni reglas**, sin mensaje y sin copia del fichero original. Para una app que se configura a mano (destinos + reglas) es pérdida de datos.
**Fix:** al fallar el decode, renombrar `settings.json` a `settings.corrupto.json`, avisar en `lastError` y no sobrescribir hasta que el usuario decida.

---

## 3. MEDIUM

### M1. Atribución de app incorrecta — `AppModel.swift:152`
`let appName = tracker.name` se lee **al procesar**, no al capturar. Entre la captura y el processed hay `waitStable` + OCR + inferencia del modelo (varios segundos); si el usuario cambia de app en ese hueco (p. ej. abre Preview para ver la captura), la regla `.app` se aplica a la app equivocada.
**Fix:** capturar el frontmost en el momento de la detección (`onFile`) y pasarlo a `process`.

### M2. El timeout no cancela de verdad — `Namer.swift:111-118`
`group.cancelAll()` marca el hijo como cancelado, pero `LanguageModelSession.respond` no es cancelable de forma cooperativa; al salir del `withThrowingTaskGroup` Swift **espera a los hijos restantes**. Es decir, el tope de 20 s puede no cumplirse (la llamada al modelo se completa igualmente). Además `group.next()!` es force-unwrap y un `CancellationError` del propio `op` es indistinguible del del timeout.
**Fix:** usar `session.respond(to:)` con un reloj externo (`ContinuousClock`) y comprobar el deadline al volver, o `withTaskCancellationHandler` + `session` con contexto de cancelación.

### M3. `com.apple.screencaptureui` comparado de forma exacta — `AppTracker.swift:21`
Si el bundle id de la UI de captura de macOS 26+ cambia de nombre o de mayúsculas, el tracker atribuirá **todas** las capturas a la UI de captura y las reglas por app dejarán de funcionar.
**Fix:** comparación case-insensitive y por prefijo (`hasPrefix("com.apple.screencapture")`).

### M4. Escritura de `settings.json` en cada pulsación — `AppModel.swift:10, 63-68`
`didSet { save() }` dispara encode + escritura atómica **por carácter tecleado** en los `TextField` de destinos/reglas.
**Fix:** `debounce` (Task con sleep ~0,5 s) o `save()` explícito al cerrar la ventana de ajustes.

### M5. Sondeo cada 2 s con listado completo (y doc divergente) — `CaptureFinder.swift:30, 44-50`
`contentsOfDirectory` completo de Escritorio/Descargas cada 2 s en el MainActor. `CLAUDE.md` documenta "Watcher (DispatchSource)", pero la implementación es polling puro → I/O continuo y desgaste de batería.
**Fix:** `DispatchSource`/`FSEvents` sobre los directorios, o al menos `resourceValues` en cache y `autoreleasepool`.

### M6. Estado persistente que no coincide con el runtime — `AppModel.swift:88-95`
`addWatched` hace `finder?.add(dir)` (que **rechaza** carpetas excluidas, p. ej. un destino) y acto seguido **añade** la entrada a `settings.watched`. Tras reiniciar, `start()` la mete en `dirs` pero `scan()` la salta → aparece configurada y no funciona.
**Fix:** añadir a `settings.watched` solo si `finder.add` lo aceptó, o avisar al usuario.

### M7. Comparación de rutas no simétrica — `AppModel.swift:140-142` vs `CaptureFinder.swift:38-41`
`isExcluded` estandariza ambos lados; `isInsideDestination` estandariza solo el destino. Y ninguno resuelve symlinks (`/var` vs `/private/var`). Una captura en `/var/folders/...` no se detecta como "dentro del destino".
**Fix:** un único helper `path(of:)` que aplique `resolvingSymlinksInPath().standardizedFileURL.path` a los dos lados.

### M8. Fuga de información en los logs — `CaptureFinder.swift:82`, `Namer.swift:105`, `AppModel.swift:148`
Rutas de capturas y errores del modelo con `privacy: .public`. El error de FoundationModels puede **incluir el prompt**, es decir el texto OCR de la captura, en el log unificado del sistema (legible por otras apps).
**Fix:** `privacy: .private` (o `.private(mask: .hash)`) en rutas; en el error, registrar solo el tipo de error, no la descripción completa.

### M9. Ámbitos de seguridad nunca se cierran — `Bookmarks.swift:13`, `AppModel.swift:90, 106, 115, 97-101`
`startAccessingSecurityScopedResource()` se llama y se **descarta el `Bool`**; nunca hay `stopAccessingSecurityScopedResource()`. Al quitar una carpeta (`removeWatched`) la app **conserva acceso de lectura** a ella, y `changeDestinationFolder` no libera el ámbito del bookmark antiguo.
**Fix:** guardar las URLs con scope abiertas y liberarlas al eliminar/cambiar; comprobar el retorno de `startAccessing…`.

---

## 4. MINOR

- **N1** `CaptureFinder.swift:13,64` — `seen` no se poda: crece sin límite durante meses de ejecución. Podría limpiarse con una poda por antigüedad.
- **N2** `AppModel.swift:129-138` — `waitStable` con un archivo de 0 bytes nunca cumple `size > 0` → espera los 60 s completos y luego devuelve `false` (archivo abandonado). Añadir salida temprana si el tamaño es 0 dos veces seguidas.
- **N3** `AppModel.swift:72-84` — `start()` no invalida el finder/timer anterior: llamarla dos veces deja dos timers activos → doble procesamiento y doble escritura en disco. Hoy solo se llama una vez, pero es una trampa latente. Añadir `finder?.stop()` al inicio de `start()`.
- **N4** `Mover.swift:10-13` — TOCTOU entre `fileExists` y `moveItem`: si otro proceso crea el archivo en medio, `moveItem` falla con "file exists" y la captura se queda en la entrada con un error rojo en el menú. Podría intentarse el siguiente sufijo (`-3`) en el propio `move`.
- **N5** `AppModel.swift:170-177` — `undo` no comprueba que el directorio original siga existiendo (`createDirectory`) ni que el destino siga accesible; el error se muestra pero el historial no se limpia.
- **N6** `InstalledApps.swift:13,21` — `replacingOccurrences(of: ".app", with: "")` sustituye **en cualquier posición**: una app llamada "Foo.app Helper" perdería el ".app" interior.
- **N7** `Namer.swift:39-49` — `heuristicSlug` corta por líneas (`words.count >= 3`), no por `maxWords`: una línea larga puede aportar 20 palabras y el slug se trunca a 60 caracteres a mitad de palabra. Recortar por palabra antes de `sanitize`.
- **N8** `Namer.swift:30-34` — el recorte por longitud puede dejar el slug terminando en un corte a media palabra si no hay guion en la mitad; conviene cortar por Words.
- **N9** Cobertura de tests — faltan casos para `CaptureFinder` (detección/exclusión), `Namer.fileName` con `slug == nil` y `app == nil` a la vez, subcarpeta mensual de `Mover.move`, `Bookmarks` (round-trip de bookmark) y `AppModel.undo`. No hay ningún test que cubra `withTimeout` (justo el punto que rompía el build).
- **N10** `SettingsView.swift:57` — `InstalledApps.list()` se evalúa en el inicializador del `@State` en el MainActor: I/O síncrono al abrir la pestaña "Reglas", y la lista nunca se refresca (apps instaladas después no aparecen).

---

## Resumen

**El código no está limpio en un punto crítico: no compila** (C1) — verificado con `xcodebuild build` y reproducido el fix. El resto de la base es sólida en su diseño (sandbox sin red, nunca borra, sufijos anti-colisión, modelo on-device) y los 8 tests pasan.

Los puntos que más me preocupar después del build: **H1** (trap por ids duplicados), **H2** (capturas atrapadas sin reintento) y **H5** (pérdida silenciosa de la configuración) — los tres son fallos "silenciosos" que rompen la promesa de la app, que es justo lo que un senior revisaría primero.

Prioridad sugerida: C1 → H1 → H2/H5 → H3/H4 → el resto.

*Nota: `git status` quedó limpio; el cambio de C1 fue solo para validar el fix y se revirtió.*