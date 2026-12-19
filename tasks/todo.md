# Tareas
- [x] Fase 1 Scaffold (project.yml, CLAUDE.md, SPEC.md)
- [x] Fase 2 Core: ScreenCaptureConfig, Watcher, Mover, nombre fallback
- [x] Fase 3 Namer: Vision + FoundationModels (compila; sin probar en vivo)
- [x] Fase 4 Router + AppTracker + Ajustes (destinos, reglas)
- [x] Fase 5 parcial: deshacer, login item, restaurar location
- [x] Tests unitarios (5/5 verdes)
- [ ] E2E real con capturas (cambia `location` del sistema → requiere OK de Jose)
- [ ] Firma/notarización o uso local; icono; vídeo probado; confirmar sin red

## Review
Build y tests OK el 2026-12-18. Pendiente validar E2E, calidad de nombres IA y detección de app frontal en capturas reales.

# Publicación Mac App Store — CaptureRouter (2026-12-18)
Decisiones de Jose: Mac App Store con sandbox · equipo DQ7D6387N8 · nombre CaptureRouter · bundle id com.polidisio.CaptureRouter · icono propio (1024 + hoja con AppIcon clásico 824/1024 y template de menubar).
- [x] 1 Renombrar proyecto a CaptureRouter (carpetas, módulo, @main, logs, docs)
- [x] 2 Sandbox: entitlements (app-sandbox, user-selected rw, bookmarks), quitar `defaults`/`killall`, carpetas con security-scoped bookmarks (vigiladas y destinos), onboarding de primera ejecución
- [x] 3 Icono: AppIcon.appiconset (tesela 824 en lienzo 1024, esquinas transparentes) + MenuBarIcon template
- [x] 4 Metadatos Store: categoría, ITSAppUsesNonExemptEncryption, PrivacyInfo.xcprivacy, firma Mac App Store
- [x] 5 Archive + validación (xcodebuild archive/exportArchive) → .pkg
- [x] 6 (parcial) Textos de ficha en store/ficha-app-store.md (descripción, palabras clave, privacidad, soporte) — **subida a App Store Connect solo con OK explícito de Jose**

## Review publicación
Archive y export OK (`dist/export/CaptureRouter.pkg`, firmado con equipo DQ7D6387N8). E2E con sandbox probado: selector de carpetas, bookmarks persistentes tras reinicio, OCR+IA, movimiento. Pendiente: crear ficha en App Store Connect, capturas de pantalla, URL de privacidad, subida (requiere OK de Jose).
