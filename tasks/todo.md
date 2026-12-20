# Tareas — CaptureRouter

## Hecho
- [x] Scaffold, Core (Mover, nombres), Namer (Vision + FoundationModels), Router, AppTracker, Ajustes
- [x] Sandbox con security-scoped bookmarks, onboarding, icono, metadatos Store, privacidad
- [x] Archive + export `.pkg` firmado (equipo DQ7D6387N8); v1.0 (1) subida a App Store Connect
- [x] Repo público `polidisio/CaptureRouter`, README es/en, política de privacidad en https://saraiba.eu/privacy/capturerouter
- [x] QA — 3 hallazgos altos corregidos (PR #2): no perder capturas (pendientes + reintento), baseline seguro, validar solapes origen/destino
- [x] Tests: 11 de robustez nuevos (SwiftPM) + CoreTests

## En curso
- [ ] Build 1.0.1 (2) a TestFlight para probar PR #2
- [ ] Prueba manual: pausar → capturar → reanudar (debe moverse sola); cerrar app con pendientes y reabrir
- [ ] ⌘U completo en Xcode (`xcodebuild test` se cuelga con el aviso de macOS en CLI)

## Pendiente (QA medios/bajos)
- [ ] App frontal al momento tardío de la captura
- [ ] Bookmarks obsoletos: renovar al detectar `isStale`
- [ ] Copia/restauración de ajustes
- [ ] Estabilidad de archivo y timeout de OCR
- [ ] LICENSE y CI (GitHub Actions)
- [ ] Mergear PR #2 tras TestFlight OK
- [ ] Sin red confirmado en build final (`nettop`/Little Snitch)

## Reglas
- Subida a App Store Connect solo con OK explícito de Jose (OK dado el 2026-12-20 para TestFlight 1.0.1 (2)).
