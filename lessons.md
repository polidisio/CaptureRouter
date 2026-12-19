# Lessons
- 2026-12-18: el test host de una app menubar arranca la app real → proteger `start()` bajo XCTest para no tocar `com.apple.screencapture`.
- 2026-12-18: nombre `Settings` choca con la escena SwiftUI `Settings`; el modelo se llama `AppSettings`.
- 2026-12-18: sed BSD (macOS) no soporta `\b`; usar perl.
- 2026-12-18: Vision .accurate tardaba ~40 s/captura (y se colgaba en un probe aparte); usar .fast. Todo paso lento de IA lleva timeout y log (OSLog, subsystem com.polidisio.CaptureRouter).
- 2026-12-18: macOS 27 ignora `com.apple.screencapture location` para ⇧⌘4; no depender de él. Spotlight NSMetadataQuery no entregó updates fiables; sondeo propio. App Store exige sandbox: toda carpeta fuera del contenedor necesita bookmark.
- 2026-12-18: app localizada es+en (Localizable.xcstrings, clave = texto en español). Cadenas fuera de vistas SwiftUI → String(localized:); IA nombra en el idioma de la UI.
