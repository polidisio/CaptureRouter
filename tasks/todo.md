# Tareas — CaptureRouter

## Hecho
- [x] Scaffold, Core (Mover, nombres), Namer (Vision + FoundationModels), Router, AppTracker, Ajustes
- [x] Sandbox con security-scoped bookmarks, onboarding, icono, metadatos Store, privacidad
- [x] Archive + export `.pkg` firmado (equipo DQ7D6387N8); v1.0 (1) subida a App Store Connect
- [x] Repo público `polidisio/CaptureRouter`, README es/en, política de privacidad en https://saraiba.eu/privacy/capturerouter
- [x] QA — 3 hallazgos altos corregidos (PR #2): no perder capturas (pendientes + reintento), baseline seguro, validar solapes origen/destino
- [x] Tests: 11 de robustez nuevos (SwiftPM) + CoreTests

## En curso
- [x] Build 1.0.1 (2) subida a App Store Connect el 2026-12-21 (19 tests OK); pendiente probar en TestFlight
- [ ] Prueba manual: pausar → capturar → reanudar (debe moverse sola); cerrar app con pendientes y reabrir
- [ ] ⌘U completo en Xcode (`xcodebuild test` se cuelga con el aviso de macOS en CLI)

## Pendiente (QA medios/bajos)
- [ ] App frontal al momento tardío de la captura
- [ ] Bookmarks obsoletos: renovar al detectar `isStale`
- [ ] Copia/restauración de ajustes
- [ ] Estabilidad de archivo y timeout de OCR
- [ ] LICENSE y CI (GitHub Actions)
- [x] PR #2 mergeado el 2026-12-21 (antes de la prueba en TestFlight)
- [ ] Sin red confirmado en build final (`nettop`/Little Snitch)

## Pendiente (revisiones nocturnas, PR #1 y #3, cerrados; informes en sus ramas code-review/*)
- [ ] Picker de destino en Reglas: tags `Optional` sobre `Binding<UUID>` (`SettingsView.swift:76`); comprobar que cambiar el destino se guarda
- [ ] `settings.json` ilegible → se carga vacío y el siguiente guardado lo sobrescribe; hacer copia y avisar
- [ ] Logs con rutas y errores del modelo en `privacy: .public` (pueden incluir texto OCR)
- [ ] Prefijo "screenshot…" mueve archivos que no son capturas (p. ej. descargas)
- [ ] `Router`: `Dictionary(uniqueKeysWithValues:)` revienta con ids duplicados
- [ ] `withTimeout` no corta si el modelo no coopera con la cancelación
- [ ] Destino renombrado: `Mover` usa la ruta guardada, no la del bookmark
- [ ] Falta `stopAccessingSecurityScopedResource` al quitar carpetas

## Reglas
- Subida a App Store Connect solo con OK explícito de Jose (OK dado el 2026-12-20 para TestFlight 1.0.1 (2)).
