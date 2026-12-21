# SPEC — CaptureRouter

**Objetivo:** capturar con ⇧⌘4/5/6 sin cambiar el gesto; cada captura se mueve a su carpeta (reglas por app/texto o destino por defecto) y se renombra on-device (Vision OCR + Foundation Models).

## Decisiones
- Sin popup. La app vive en la barra de menús (`LSUIElement`).
- **No toca ajustes del sistema.** `com.apple.screencapture location` se ignora en macOS 27 y App Store exige sandbox: la app *vigila* las carpetas donde macOS guarda las capturas (Escritorio, Descargas…) y mueve desde ahí.
- Carpetas vigiladas y destinos los elige el usuario con el selector de macOS; el permiso se guarda como security-scoped bookmark. No hay carpeta de entrada propia.
- Destinos editables, subcarpeta mensual opcional (`AAAA-MM`). Vídeo (⇧⌘5) se mueve sin OCR.
- Sin red, sin cuentas, sin analíticas. Textos es/en (`Localizable.xcstrings`, clave = texto en español).

## Comportamiento
1. **Detección.** `CaptureFinder` sondea cada 2 s las carpetas vigiladas. Es captura si tiene el xattr `kMDItemIsScreenCapture` o el nombre empieza por un prefijo conocido, y la extensión es png/jpg/jpeg/heic/tiff/mov/mp4.
2. **Baseline.** Lo que ya existe al arrancar (o al añadir la carpeta) no se toca. Si una carpeta no se puede leer al arrancar, su baseline se toma cuando vuelve el acceso: nunca se procesan capturas históricas.
3. **Pipeline** (`AppModel.process`): esperar a que el archivo se estabilice → OCR → `Router` (reglas en orden, si no destino por defecto) → `Namer` (IA local; sin IA, texto principal; sin texto, fecha+app) → `Mover`.
4. **Pendientes, nunca pérdida.** Una captura se marca como vista solo al terminar (`complete(.finished)`). En pausa, sin destino, archivo inestable o fallo al mover queda *pendiente* y se reintenta: al vencer un plazo (30 s en fallos), al cambiar los ajustes (p. ej. quitar la pausa) o al reiniciar la app (`pending.json` en Application Support).
5. **Solapes.** Un destino no puede ser igual ni padre de una carpeta vigilada (ni al revés): se rechaza con aviso en onboarding y Ajustes. Una configuración heredada incoherente se avisa en la UI y no se muestra en verde.
6. **Permisos rotos.** Un bookmark que no resuelve se muestra en la UI y se conserva en ajustes; volver a elegir la carpeta lo renueva.
7. **Seguridad de archivos.** Nunca borra ni sobrescribe; duplicados con sufijo `-2`, `-3`… Deshacer devuelve la captura a su sitio (historial en memoria, últimas 10).

## Verificación
1. `xcodebuild … test` verde. Los tests de `Core` (finder, mover, bookmarks, solapes) no necesitan la app: ver `CaptureRouterTests/RobustnessTests.swift`.
2. E2E manual: elegir carpetas en el onboarding, capturar con ⇧⌘4 desde Teams/Xcode/Safari → archivo en el destino correcto con nombre sensato; la carpeta vigilada queda sin la captura.
3. Casos: sin texto, vídeo, duplicado, destino desmontado, modelo no disponible, **pausa → captura → despausar (debe moverse sola)**, cerrar la app durante el proceso y reabrir.
4. Sin tráfico de red.
