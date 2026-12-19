# CaptureRouter

[Español](#español) · [English](#english)

---

## Español

App de barra de menús para macOS que ordena y renombra tus capturas de pantalla **sin cambiar tu forma de trabajar**. Sigues usando ⇧⌘4, ⇧⌘5 y ⇧⌘6; CaptureRouter se encarga del resto.

### Qué hace
- Mueve cada captura a la carpeta que toca, según reglas por app (Teams, Xcode, Safari…), por texto que aparece en la captura, o a un destino por defecto.
- La renombra con un título descriptivo, por ejemplo `2026-12-18_Teams_plan-migracion-firewall.png`.
- Permite deshacer con un clic desde la barra de menús.
- Subcarpeta mensual opcional, pausa, inicio al abrir sesión. El vídeo (⇧⌘5) se mueve sin OCR.

### Privacidad
Todo ocurre en tu Mac. El texto se lee con Vision (OCR) y el título lo propone el modelo local de Apple Intelligence (FoundationModels). Sin red, sin cuentas, sin analíticas. Solo accede a las carpetas que tú autorizas (App Sandbox + security-scoped bookmarks). [Política de privacidad completa](https://saraiba.eu/privacy/capturerouter).

### Seguridad de tus archivos
Nunca borra ni sobrescribe: ante cualquier error la captura se queda donde estaba, y un nombre duplicado recibe un sufijo (`-2`).

### Requisitos
macOS 26 o posterior. Sin Apple Intelligence funciona igualmente, nombrando con el texto principal de la captura.

### Compilar
Requiere Xcode y [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate   # project.yml -> CaptureRouter.xcodeproj
xcodebuild -project CaptureRouter.xcodeproj -scheme CaptureRouter -destination 'platform=macOS' build
xcodebuild -project CaptureRouter.xcodeproj -scheme CaptureRouter -destination 'platform=macOS' test
```

### Estructura
```
CaptureRouter/App/     AppModel (pipeline), vistas SwiftUI
CaptureRouter/Core/    CaptureFinder, AppTracker, Router, Namer (OCR + IA), Mover, Bookmarks
CaptureRouter/Models/  Destination, Rule, AppSettings
CaptureRouterTests/    Swift Testing
```
Flujo: captura → carpeta vigilada → OCR → reglas → nombre → mover al destino.

---

## English

macOS menu bar app that sorts and renames your screenshots **without changing how you work**. Keep using ⇧⌘4, ⇧⌘5 and ⇧⌘6; CaptureRouter does the rest.

### What it does
- Moves each screenshot to the right folder, using per-app rules (Teams, Xcode, Safari…), rules on text found in the capture, or a default destination.
- Renames it with a descriptive title, e.g. `2026-12-18_Teams_migration-plan.png`.
- One-click undo from the menu bar.
- Optional monthly subfolder, pause, launch at login. Video (⇧⌘5) is moved without OCR.

### Privacy
Everything happens on your Mac. Text is read with Vision (OCR) and the title is proposed by Apple Intelligence's on-device model (FoundationModels). No network, no accounts, no analytics. It only accesses folders you authorize (App Sandbox + security-scoped bookmarks). [Full privacy policy](https://saraiba.eu/privacy/capturerouter).

### File safety
It never deletes or overwrites: on any error the screenshot stays where it was, and a duplicate name gets a suffix (`-2`).

### Requirements
macOS 26 or later. Works without Apple Intelligence too, naming from the main text of the capture.

### Build
Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). See the commands above.

---

Related: [SPEC.md](SPEC.md), [CLAUDE.md](CLAUDE.md), [store/ficha-app-store.md](store/ficha-app-store.md)
