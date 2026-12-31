# Contexto de Traspaso: Remoto → Local (`StoryFrame Studio`)

Archivo generado para continuar el desarrollo en **Antigravity App (modo Local)** en Windows sin perder el historial, decisiones ni avances de la sesión remota.

---

## 1. Resumen del proyecto y arquitectura clave
- **Repositorio:** `https://github.com/yivifix-dev/storyframe-studio.git` (rama `main`, último release `v1.13.0`, commit `96827ed`).
- **Stack:** Flutter 3.50 / Dart 3.14 (Windows Desktop) + scripts Python para **Blender** (`blender_engine/render_scene.py`, etc.) + **Gemini API** (`lib/services/gemini_service.dart`).
- **Persistencia local en Windows:**
  - `SharedPreferences` en `%APPDATA%\com.storyframe\storyframe_studio\shared_preferences.json` (clave `storyframe_projects_v1`).
  - Los campos exclusivos locales (fórmulas virales, inspiraciones, Roblox 3D, etc.) van en `StoryboardProject.toLocalMap()`. **No** añadir columnas inexistentes a `toSupabaseRow()` / `toMap()`.
- **Supabase:** El proyecto `YIVIFIX-2` (`lvenkgasjegsuaerkozu`) no tiene tablas `sb_*` creadas; la app trabaja en **modo Local** (botón superior `Local / Nube`).
- **Compilación automática (CI):** `.github/workflows/build-windows.yml` compila `.exe` en cada push a `main` y publica el ZIP `StoryFrame-Studio-Windows-x64.zip`.

---

## 2. Entorno y PC actual del usuario
- **SO:** Windows x64
- **Hardware:** ASUS TUF GAMING B850 · AMD Ryzen 5 8600G (gráfica integrada Radeon 760M) · 32 GB RAM DDR5
- **Software:** Blender 5.x (instalado vía `winget`), Gemini API (tier gratuito)
- **Proyecto activo dentro de la app:** **SoyVoly** (2 episodios, 29 escenas).

---

## 3. Cambios ya implementados y publicados en `main` durante el chat
1. **`v1.12.1` (`358b5a8`) — Agente 3 Guionista y resiliencia Gemini:**
   - Generación en 2 fases acto por acto para evitar `TimeoutException` de 2 min.
   - Fallback automático ante errores `503`/timeout en `GeminiService.buildGeminiTextFallbacks` (`gemini-3.5-flash-lite`, `gemini-2.5-flash`, `gemini-2.5-flash-lite`, `gemini-3.8-flash`, `gemini-2.5-pro`).
2. **`v1.12.2` (`3652f51`) — Compatibilidad con Blender 5.x:**
   - `media_type="VIDEO"`, uso de VSE `strips`, `duration/right_handle`, guardas para `use_nodes` y Cycles denoiser, y `--python-exit-code 1`.
3. **`v1.13.0` (`96827ed`) — Progreso en vivo y control del render:**
   - Banner de progreso en vivo (`lib/widgets/blender_render_progress_banner.dart`) con porcentaje, ETA y pasos desde `STORYFRAME_PROGRESS|...` en `render_scene.py`.
   - `BlenderProcessControl` en `lib/services/blender_io_real.dart` para **Pausar / Reanudar / Cancelar** (`NtSuspendProcess`/`NtResumeProcess` en Windows, `SIGSTOP`/`SIGCONT` en POSIX, `taskkill`).
   - 13/13 tests pasando (`flutter test`).

### Decisiones descartadas
- **Respaldo / subida a Google Drive:** Se inició una implementación, pero el usuario decidió **no incluirla** (`git stash` descartado en la VM remota; `main` está limpio en `v1.13.0`).

---

## 4. Problema actual abierto (para resolver en Local)
Al cambiar a este PC nuevo, la barra superior de StoryFrame Studio muestra **`Blender OK`**, **`Gemini OK`** y **`Local / Nube`** (ya está en modo Local), pero:
1. **No renderiza** al pulsar **Render 3D** (ni Render Episodio MP4).
2. **Tampoco genera las imágenes** al pulsar **IA 100%** / Keyframe con IA.

### Sospechas principales a revisar en vivo
- **Blender:** Ruta/permisos en este PC, o incompatibilidad de configuración de Cycles/EEVEE/denoiser con Blender 5.x y la iGPU **Radeon 760M** del Ryzen 5 8600G.
- **Imágenes IA:** Clave de Gemini en este PC o límite de cuota diaria gratuita (`429`) / modelo de imagen configurado en `GeminiService`.

---

## 5. Próximos pasos sugeridos para el agente local
1. Verificar entorno en Windows (`git`, `flutter doctor`, Visual Studio Desktop C++ workload) e instalar lo que falte si el usuario lo autoriza.
2. Ejecutar `flutter pub get` y `flutter run -d windows`.
3. Pedir al usuario que pulse **Render 3D** e **IA 100%** mientras corre en debug para capturar el error exacto en consola y corregirlo directamente sobre el código local.
4. Mantener `flutter test` y `flutter analyze --no-fatal-infos` en verde antes de hacer commit/push a `main`.
