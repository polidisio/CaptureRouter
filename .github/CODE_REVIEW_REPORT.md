# Code Review Report: CaptureRouter
Generated: 2026-12-20T00:09:42.759751

He revisado los 15 archivos Swift del repo, y además he compilado el proyecto para verificar el estado real. Resumen de la revisión:

---

# Revisión de código — CaptureRouter

**Estado verificado:** `xcodebuild ... build` → **BUILD FAILED** (1 error de compilación). `xcodebuild ... test` no puede pasar. El código en `main` no compila con el toolchain actual (Xcode 26.3 / Swift 6.2.4).

---

_CRITICAL findings withheld from this public PR pending verification against the source code._

## 2. HIGH

### H1. `withTimeout` no es un timeout real (verificado empíricamente)
**`CaptureRouter/Core/Namer.swift:111-118`**

`withThrowingTaskGroup` **espera a que terminen todas las tareas hijas** al salir del body. Reproducido con un op no cooperativo con cancelación:

| op | timeout | elapsed real |
|---|---|---|
| `Task.sleep` (cooperativo) | 1 s | **1.03 s** ✅ |
| continuation no cancelable | 1 s | **8.58 s** ❌ |

`cancelAll()` es cooperativo: si `session.respond` no comprueba `Task.isCancelled`, el pipeline se queda bloqueado durante toda la latencia del modelo (minutos), en el hilo principal logical del pipeline. Además el grupo **no devuelve el resultado del op** si el op cancela primero, y `group.next()!` compite con la tarea del timeout (resultado no determinista en el límite).

**Fix:** medir el tiempo dentro del op y comprobar `Task.isCancelled`, o usar `withThrowingTaskGroup` con `group.next()` + `group.cancelAll()` y un op que respete cancelación explícitamente; alternativamente un `Task` con `Clock` + `continuation` que no espere a los hijos.

### H2. Pérdida silenciosa de ajustes (sin migración ni aviso)
**`CaptureRouter/App/AppModel.swift:58-60` y `:63-68`**

```swift
if let data = try? Data(contentsOf: Self.storeURL), let s = try? JSONDecoder().decode(AppSettings.self, from: data) { settings = s }
else { settings = .makeDefault() }
```
Si el JSON está corrupto o el esquema cambia (app update), se carga `AppSettings()` vacío **sin avisar**; el siguiente `save()` (disparado por cualquier cambio) **sobrescribe el archivo original** → se pierden destinos y reglas definitivamente. Además `save()` descarta el error (`try? data.write`) sin log.

**Fix:** guardar copia del archivo original antes de sobrescribir, registrar el error con `Logger`, avisar al usuario (`lastError`) y versionar el esquema (`settingsVersion`) con ruta de migración.

### H3. `Destination.url` usa la ruta guardada, no el bookmark resuelto → recrea carpetas obsoletas
**`CaptureRouter/Models/Models.swift:8`, `CaptureRouter/Core/Mover.swift:19-24`, `CaptureRouter/App/AppModel.swift:140-142`**

`Destination.url` se deriva de `path` (string). Si el usuario renombra o mueve la carpeta destino, la ruta guardada queda obsoleta y `Mover.move` hace `createDirectory(withIntermediateDirectories: true)` → **recrea la carpeta antigua** y deja las capturas en el sitio equivocado (o el move falla por sandbox). `isInsideDestination` tiene el mismo problema.

**Fix:** resolver el bookmark en el momento del uso (`Bookmarks.resolve(d.bookmark) ?? d.url`) y usar esa URL en `Mover.move` e `isInsideDestination`; nunca `createDirectory` sobre una ruta persistida sin verificar que existe.

### H4. La app de origen se lee en el momento de procesar, no en el de la captura
**`CaptureRouter/Core/AppTracker.swift`, `CaptureRouter/App/AppModel.swift:151-153`**

`tracker.name` se consulta cuando termina `waitStable` (hasta **60 s** después de la captura). Si el usuario cambió de app en ese intervalo, la captura se enruta a las reglas de la app equivocada.

**Fix:** capturar el nombre/bundle de la app activa en el momento en que se detecta el archivo (en `CaptureFinder.scan`/`onFile`) y pasarlo a `process(url, app:)`.

### H5. El `Picker` de destino en Reglas no puede funcionar (tipos de tag incompatibles)
**`CaptureRouter/App/SettingsView.swift:75-77`**

`selection: $r.destinationID` es `Binding<UUID>` (no opcional) pero los tags son `Text($0.name).tag(Optional($0.id))` → `UUID?`. SwiftUI no encuentra tag coincidente y no puede escribir un `UUID?` en un binding `UUID`: el destino de la regla queda vacío/ilegible → la regla enruta a la carpeta equivocada.

**Fix:** `.tag($0.id)` (sin `Optional`) — igual que en `SettingsView:12` y `MenuBarView:14`, donde sí es `UUID?` y por tanto correcto.

### H6. Ciclo de vida de las carpetas vigiladas basado en cadenas de ruta frágiles
**`CaptureRouter/App/AppModel.swift:97-101`, `:88-95`**

`removeWatched` borra de `settings.watched` comparando `$0.path == dir.path`, donde `dir` viene de `finder.watched` (URL **resuelta** del bookmark) y `path` es el string guardado. Si divergen (symlink, prefijo `/private`, carpeta renombrada), el borrado **falla en silencio** y la carpeta se vuelve a vigilar en el siguiente arranque.

**Fix:** identificar la carpeta por el bookmark (o por un UUID estable) en lugar de por la ruta; guardar en `WatchedFolder` el URL canónico que se grabó.

---

## 3. MEDIUM

### M1. `seen` crece sin límite + listado completo cada 2 s
**`CaptureRouter/Core/CaptureFinder.swift:64, 80-84`**

`baseline()` mete **todos** los ficheros de la carpeta vigilada (no solo capturas) en `seen`, y el set nunca se poda (ni al borrar el fichero en disco, ni al reiniciar). Con `~/Downloads` grande son decenas de miles de rutas en memoria para siempre. Además se hace `contentsOfDirectory` completo de cada carpeta cada 2 s.

**Fix:** podar `seen` de las entradas cuyo fichero ya no existe en cada `scan`; almacenar solo rutas de capturas (filtrar por `isCapture` en `baseline`).

### M2. Escritura a disco en el hilo principal por cada tecla
**`CaptureRouter/App/AppModel.swift:10, 63-68`**

`var settings: AppSettings { didSet { save() } }` → cada pulsación en el `TextField` de nombre de destino (`SettingsView:38`) dispara un `JSONEncoder` + `write(.atomic)` síncrono en el `@MainActor`.

**Fix:** debounce la persistencia (`.task` con `sleep`) o escribir en background.

### M3. Fuga de rutas y contenido de capturas en el log unificado
**`CaptureRouter/Core/CaptureFinder.swift:82`, `CaptureRouter/App/AppModel.swift:148`, `CaptureRouter/Core/Namer.swift:105`**

`privacy: .public` en rutas completas de capturas (contienen nombre de usuario y nombre de documento) y en `String(describing: error)` del modelo, que puede **embeber el prompt con el texto OCR de la captura**. Contradice la regla del proyecto de no exponer datos privados en logs.

**Fix:** `privacy: .private` (o `.auto`) en rutas; loguear solo `error.localizedDescription`/código, nunca la descripción completa del error del modelo.

### M4. `InstalledApps.list()` en el hilo principal al abrir la pestaña Reglas
**`CaptureRouter/Core/InstalledApps.swift:5`, `CaptureRouter/App/SettingsView.swift:57`**

`@State private var apps = InstalledApps.list()` se evalúa en el hilo principal y recorre `/Applications` + subcarpetas con `contentsOfDirectory` y `fileExists` por cada app → tirón de UI al abrir Ajustes.

**Fix:** cargar en una `Task` con `await Task.detached` y asignar al `@State`.

### M5. Mutación de `settings.rules` durante la iteración del `ForEach`
**`CaptureRouter/App/SettingsView.swift:78`**

`model.settings.rules.removeAll { $0.id == $r.id }` dentro del body del `ForEach` sobre el mismo binding → puede lanzar "Modifying state during view update".

**Fix:** usar `$m.settings.rules` con `delete`/índice, o mover la mutación a un método del modelo.

### M6. Una sesión de Foundation Models por captura, sin límite de concurrencia
**`CaptureRouter/Core/Namer.swift:98`**

Cada captura crea su propia `LanguageModelSession`; varias capturas seguidas → sesiones concurrentes → el modelo puede rechazar por recursos y caer al fallback heurístico. No hay límite ni reutilización de sesión.

**Fix:** una sesión reutilizable en `AppModel` (o un actor) y un `Semaphore`/`Task` serializado para el nombre.

### M7. Grabaciones largas: nunca se procesan y nunca se reintentan
**`CaptureRouter/App/AppModel.swift:129-138`**

`waitStable` espera máx. 120×500 ms = **60 s**. Una grabación de pantalla de >60 s devuelve `ok == false` → `process` aborta; pero el archivo ya está en `seen` (`CaptureFinder:81`), así que **no se reintentará** hasta reiniciar la app (y `baseline()` lo marcará como visto).

**Fix:** para vídeo, esperar a que el tamaño se estabilice con un límite mayor, o reencolar los fallidos y no marcarlos como vistos.

### M8. Falsos positivos: se mueven ficheros que no son capturas
**`CaptureRouter/Core/CaptureFinder.swift:67-72`**

La heurística por prefijo (`screenshot`, `captura de pantalla`…) captura cualquier fichero del usuario que empiece por esos textos (p. ej. `screenshot-2024.png` descargado de una web) y lo **mueve fuera** de Descargas/Escritorio. `isCapture` no valida el xattr cuando el nombre coincide.

**Fix:** exigir el xattr de captura, o comprobar la coincidencia del prefijo solo como refuerzo de la extensión (y ofrecer una opción "solo xattr").

### M9. `startAccessingSecurityScopedResource` nunca se balancea
**`CaptureRouter/Core/Bookmarks.swift:13`, `CaptureRouter/App/AppModel.swift:77-78, 90, 106, 115`**

Se llama `start…` por cada `resolve` en cada arranque y otra vez al añadir destino/carpeta, y **nunca** se llama `stopAccessing…`. Al quitar una carpeta (`removeWatched`/`removeDestination`) la app sigue teniendo acceso a ella (permiso residual) y el contador de accesos crece.

**Fix:** mantener un diccionario `[URL: Int]` de accesos abiertos y llamar a `stopAccessingSecurityScopedResource` al eliminar la carpeta.

---

## 4. MINOR

- **Longitud del nombre** — `Namer.fileName` (`Namer.swift:61-71`) concatena fecha (10) + app (≤20) + slug (≤60) → hasta **~96 caracteres**, por encima del límite de ≤60 de `CLAUDE.md`. Reservar presupuesto: slug ≤ 60 − longitud de fecha/app, o recortar el slug al construir el nombre final.
- **Extensión vacía** — `Namer.fileName` con `ext == ""` deja un punto final (`2026-12-20_App.`). Usar `pathExtension` con fallback (`png`).
- **`sanitize` corta a media palabra** — `Namer.swift:30-34`: si el último guion cae en la primera mitad del límite, no se recorta y el nombre queda truncado sin guion final. Recortar siempre por el último guion disponible.
- **`group.next()!`** — unwrap forzado en `Namer.swift:116`; usar `guard let` para evitar un crash teórico.
- **El timeout se loguea como error** — `Namer.swift:104-106`: un `CancellationError` por timeout正常的 se reporta como "suggestSlug falló". Distinguir `CancellationError` (info) de error real.
- **TOCTOU en `Mover.uniqueURL`** — `Mover.swift:5-15`: comprueba existencia y luego mueve; si aparece un fichero entre medias, `moveItem` lanza y la captura se queda en la entrada (no sobrescribe → correcto, pero genera error visible). Aceptable; documentarlo.
- **`FileManager.displayName(atPath:)`** está obsoleto desde macOS 12 → usar `URL.resourceValues(forKeys: [.localizedNameKey])` (`InstalledApps.swift:13, 21`).
- **`AppModel.start()` puede crear un segundo `CaptureFinder`** (`AppModel.swift:83`) dejando el timer anterior vivo. Centralizar la instancia.
- **Deriva documental** — `CLAUDE.md` describe `Watcher (DispatchSource)`, `~/Pictures/Capturas/_Entrada` y `Core/ScreenCaptureConfig.swift`; el código real usa sondeo cada 2 s, carpetas elegidas por el usuario y no tiene `ScreenCaptureConfig`. Actualizar `CLAUDE.md`/`SPEC.md` (el flujo real es más simple y mejor).
- **`history` no se persiste** → "Deshacer" solo funciona en la sesión actual. Si es intencionado, indicarlo en la UI.

---

## Lo que está bien
- El diseño de "solo mover, nunca borrar" se respeta: `moveItem` falla en vez de sobrescribir, y `Mover.uniqueURL` añade sufijos `-2, -3…` (con test).
- `sanitize` y `heuristicSlug` son puros y están cubiertos por tests unitarios razonables.
- Sin red, sin analytics, OCR/IA solo locales — coherente con la política de privacidad del proyecto.
- `Router.route` es determinista y con fallback claro; bien cubierto por tests.
- Los logs usan `OSLog` con subsistema propio, y la guarda de `XCTest` evita que la app toque `com.apple.screencapture` en tests.

**Prioridad de arreglo:** C1 (build) → H2/H3 (pérdida de datos) → H4/H5/H6 (routing y gestión de carpetas) → H1 (timeout) → bloque MEDIUM.