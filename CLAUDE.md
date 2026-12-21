# CLAUDE.md — CaptureRouter

> Reglas para coding agents en este proyecto. Origen de las reglas de Jose: vault Obsidian `Saraiba` (`CLAUDE.md`, `shared/coding-best-practices.md`, `shared/projects-claude/CLAUDE.md`).

## Project Info
- **Qué es:** app de barra de menús para macOS. Deja capturar con ⇧⌘4/5/6 igual que siempre, y mueve cada captura a la carpeta que toca (reglas o destino por defecto) renombrándola con IA **on-device**.
- **Owner:** Jose Maudisio (@polidisio) · **Actualizado:** 2026-12-20 · **Estado:** [ACTIVE] v1.0 subida a App Store Connect; repo público `github.com/polidisio/CaptureRouter`. 1.0.1 (2) en TestFlight con las correcciones del QA (PR #2 mergeado). Ver `SPEC.md` y `tasks/todo.md`.

## Quick Start
```bash
xcodegen generate                              # project.yml -> CaptureRouter.xcodeproj (no se versiona)
xcodebuild -project CaptureRouter.xcodeproj -scheme CaptureRouter -destination 'platform=macOS' build
xcodebuild -project CaptureRouter.xcodeproj -scheme CaptureRouter -destination 'platform=macOS' test
```

## Tech Stack
Swift 6 · SwiftUI `MenuBarExtra` (`LSUIElement`) · macOS 26+ · Vision (OCR) · FoundationModels (`@Generable`, modelo local) · `SMAppService` (login item) · **App Sandbox** (Mac App Store): carpetas elegidas por el usuario con security-scoped bookmarks (`Core/Bookmarks.swift`) · **sin red**.

## Estructura
```
CaptureRouter/App/     AppModel (pipeline, @Observable), CaptureRouterApp, MenuBarView, SettingsView
CaptureRouter/Core/    CaptureFinder (sondeo cada 2 s + pendientes), FolderOverlap, Bookmarks, AppTracker, Router (reglas), Namer (OCR+IA+sanitize), Mover, InstalledApps
CaptureRouter/Models/  Destination, WatchedFolder, Rule, AppSettings (JSON en Application Support/CaptureRouter/settings.json; pendientes en pending.json)
CaptureRouterTests/    Swift Testing: CoreTests (sanitize, router, colisiones…), RobustnessTests (reintentos, baseline, bookmarks, solapes)
```
Flujo: carpeta vigilada (elegida por el usuario) → CaptureFinder → `AppModel.process` (archivo estable → OCR → Router → Namer → Mover) → destino[/AAAA-MM]. No hay carpeta de entrada propia. Detalle en `SPEC.md`.

## Reglas específicas del proyecto (críticas)
- **Nunca borrar capturas.** Solo mover; ante cualquier error el archivo queda donde estaba, como *pendiente*, y se reintenta (`CaptureFinder.complete`: solo `.finished` lo marca como visto). Nombres duplicados → sufijo `-2`, jamás sobrescribir.
- No modificar ajustes del sistema (`com.apple.screencapture location` se ignora en macOS 27). La app solo vigila carpetas autorizadas por el usuario (sondeo cada 2 s). Bajo XCTest `AppDelegate` no arranca nada.
- Un destino nunca es igual ni padre de una carpeta vigilada (`FolderOverlap`); se valida en `AppModel.addWatched/addDestination/changeDestinationFolder`.
- Publicación: bundle `com.polidisio.CaptureRouter`, equipo DQ7D6387N8, ficha en `store/ficha-app-store.md`, privacidad en `https://saraiba.eu/privacy/capturerouter`. v1.0 ya subida; cualquier versión nueva a App Store Connect solo con OK explícito de Jose.
- Privacidad: OCR e IA solo locales. No añadir red, analytics ni APIs cloud sin pedirlo explícitamente (Jose trabaja en seguridad/ISMS).
- Nombres de archivo: ASCII, guiones, ≤60 chars (`Namer.sanitize`).

## Reglas de Jose (del vault)
**Idioma/comunicación:** responder en español; conciso pero completo; explicar el "por qué"; si no sabes algo, decirlo, no inventar.

**Workflow:**
- Tarea con >3 pasos → plan primero en `tasks/todo.md`, confirmar antes de empezar, marcar progreso, añadir review al final.
- Si algo sale mal: parar y replanear. Tras cada corrección de Jose, anotar en `lessons.md` (qué falló, por qué, cómo evitarlo).
- **Proof of work:** nada es "done" sin tests pasando, logs revisados y diff comparado. Pregúntate: ¿lo aprobaría un senior engineer?
- Bugs: arreglar con logs y tests de forma autónoma, causa raíz, sin parches temporales.

**Principios:** cambio más pequeño posible; tocar solo lo necesario; DRY; elegancia sobre hacks; preferir editar a crear archivos; seguir convenciones existentes.

**Seguridad:** nunca hardcodear credenciales/tokens (van a Vaultwarden, no al vault ni al repo); no exfiltrar datos privados; validar input; no exponer secretos en logs.

**Acciones destructivas:** pedir confirmación antes. En el vault: nada se borra, se archiva en `archive/`.

**Git:** commits `feat: / fix: / docs: / refactor: / test:` con mensaje descriptivo. Repo previsto `github.com/polidisio/CaptureRouter`.

**Vault Obsidian** (`~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Saraiba/`): solo lectura como referencia; si hay que dejar algo, va a `inbox/`, nunca a otras carpetas ni editar su `CLAUDE.md`/`index.md`. Enlaces con ruta completa y alias.

## Testing
`xcodebuild ... test` debe pasar antes de dar nada por hecho. E2E manual: ver "Verificación" en `SPEC.md`.
Si `xcodebuild test` se queda parado al arrancar la app de pruebas (ventana de macOS pendiente), los tests de `Core` se pueden ejecutar sin la app con un paquete SwiftPM que compile `CaptureFinder`, `FolderOverlap`, `Bookmarks`, `Mover` y `Models`. No sustituye a la ejecución completa.
En tests de archivos usar rutas reales (`realpath`): el listado de macOS devuelve `/private/var/...`, no `/var/...`.

## Debugging
| Síntoma | Pista |
|---------|-------|
| Capturas siguen en Escritorio/Downloads | ¿Carpeta en «Vigilar» sin acceso o con ⚠︎? ¿App en pausa o sin destino? Quedan *pendientes* y se reintentan al cambiar ajustes; log `category: finder` / `pipeline` (OSLog, subsystem `com.polidisio.CaptureRouter`) |
| Carpeta vigilada en naranja «coincide con un destino» | Un destino es igual o padre de ella (config antigua); cambiar uno de los dos |
| Nombre siempre fallback (fecha+app) | modelo no disponible (`SystemLanguageModel.default.availability`) u OCR < 12 caracteres |
| Tests no cargan bundle (dlopen) | hardened runtime solo en Release (ver `project.yml`) |
