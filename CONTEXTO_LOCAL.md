# Contexto de Traspaso: Remoto → Local (`StoryFrame Studio`)

Archivo generado para continuar el desarrollo en **Antigravity App (modo Local)** en Windows sin perder el historial, decisiones ni avances de la sesión remota.

---

## 1. Resumen del proyecto y arquitectura clave
- **Repositorio:** `https://github.com/yivifix-dev/storyframe-studio.git` (rama `main`, último release `v1.14.0`, commit `737044f`).
- **Stack:** Flutter 3.50 / Dart 3.14 (Windows Desktop) + scripts Python para **Blender** (`blender_engine/render_scene.py`, `preview_character.py`, `roblox_character.py`, `roblox_environments.py`) + **Gemini API** (`lib/services/gemini_service.dart`).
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
   - Fallback automático ante errores `503`/timeout en `GeminiService.buildGeminiTextFallbacks`.
2. **`v1.12.2` (`3652f51`) — Compatibilidad con Blender 5.x:**
   - `media_type="VIDEO"`, uso de VSE `strips`, `duration/right_handle`, guardas para `use_nodes` y Cycles denoiser, y `--python-exit-code 1`.
3. **`v1.13.0` (`96827ed`) — Progreso en vivo y control del render:**
   - Banner de progreso en vivo (`lib/widgets/blender_render_progress_banner.dart`) con porcentaje, ETA y pasos desde `STORYFRAME_PROGRESS|...`.
   - `BlenderProcessControl` en `lib/services/blender_io_real.dart` para **Pausar / Reanudar / Cancelar** (`NtSuspendProcess`/`NtResumeProcess` en Windows).
4. **`v1.14.0` (`737044f`) — Menú `Personajes 3D`, estilo juguete mate voxel SoyVoly y Visor 360°:**
   - **Nueva pestaña `Personajes 3D`** (`lib/widgets/character_creator_view.dart`, `StudioTab.characters`): crear/editar personajes directo desde la app (presets **Aviador Pro**, **Inspector Pro**, **Oficinista**, colores, emblemas de pecho, mangas 2 tonos, reloj, trajes `casual`/`suit_tie`/`clerk_shirt`, objetos en mano `clipboard`/`stamp`, importador `.glb`/`.blend`).
   - **Vista previa Blender + Link 360°:** `blender_engine/preview_character.py` y `BlenderRenderService.renderCharacterPreview` renderizan hoja turnaround (Frente / 3/4 / Espalda), exportan `.glb`/`.blend` y generan un visor HTML autónomo (`*_visor3d.html`).
   - **Motor Blender mejorado:** bordes nítidos (`0.014`), casco `aviator_goggles`, `officer_cap` con lentes, `hair_parted`, tenis multiparte y nuevo escenario **Pueblo SoyVoly (`soyvoly_town`)** en `blender_engine/roblox_environments.py`.
   - **Skill creada en el repo:** `.agents/skills/roblox-character-designer/SKILL.md`.
   - 15/15 pruebas pasando (`flutter test`).

### Decisiones descartadas
- **Respaldo / subida a Google Drive:** Descartado por el usuario (`main` limpio).

---

## 4. Siguiente mejora comentada (pendiente si el usuario la pide en Local)
- Añadir en la pestaña **`Personajes 3D`** un botón **"Generar diseño con IA (Gemini)"** que acepte **instrucciones de texto o una imagen de referencia** y rellene automáticamente la configuración `blender3dConfig` del personaje usando `GeminiService`.
- Además, si en el PC nuevo sigue fallando Render 3D o imágenes IA al correr `flutter run -d windows`, revisar logs en vivo (Blender / Radeon 760M o cuota `429` de Gemini).
