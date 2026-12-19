# SPEC — CaptureRouter
Plan aprobado: `~/.claude/plans/por-mi-trabajo-saco-refactored-scroll-of-6430dddb-cb1a-4e4f-9039-9894ffb360fb.md`.

**Objetivo:** capturar con ⇧⌘4/5/6 sin cambiar el gesto; destino automático (reglas por app/texto o destino por defecto) y nombre generado on-device (Vision OCR + Foundation Models).

**Decisiones:** sin popup; destinos editables (raíz `~/Pictures/Capturas` + rutas arbitrarias); subcarpeta mensual opcional; vídeo (⇧⌘5) se mueve sin OCR.

## Verificación
1. `xcodebuild test` verde.
2. E2E: lanzar app (acepta cambiar `location`), `screencapture -x` y ⇧⌘4 desde Teams/Xcode/Safari → archivo en destino correcto con nombre sensato; `_Entrada` vacía.
3. Casos: sin texto, vídeo, duplicado, destino desmontado, modelo no disponible, pausa.
4. `defaults read com.apple.screencapture location` antes / durante / tras "Restaurar".
5. Sin tráfico de red.
