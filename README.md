# StoryFrame Studio (Flutter + Dart + Supabase)

Aplicación personal (sin registro obligatorio) construida en **Flutter & Dart** con almacenamiento **híbrido Local + Nube en Supabase** para crear **Storyboards**, organizar **Proyectos → Episodios → Escenas**, mantener una **Biblia de Personajes, Escenarios y Objetos**, grabar notas de voz o subir pistas de audio, reproducir **Animatics** y generar **Prompts Anti-Alucinación para IA de Video** (Veo, Sora, Kling, Runway, Luma).

## Arquitectura de Datos

```
Proyecto (Estilo visual global, Paleta, Reglas anti-alucinación)
├── Biblia del Proyecto (compartida en todos los episodios)
│   ├── Personajes (apariencia física y vestuario invariable)
│   ├── Escenarios / Locaciones (descripción fija e iluminación)
│   └── Objetos / Props (materiales y detalles exactos)
└── Episodios
    └── Storyboard (Escenas / Viñetas reordenables con Drag & Drop)
        ├── Numeración automática (#01, #02…)
        ├── Dimensión configurable (21:9, 16:9, 4:3, 1:1, 3:4, 9:16 + 1 o 2 cols)
        ├── Boceto dibujado o imagen subida
        ├── Contexto, Narrativa (Inicio → Desarrollo → Cierre) y Diálogo
        ├── Puente de continuidad + Asistente IA Anti-Alucinación
        └── Duración (s) + Pistas de Audio / Grabaciones de Voz
```

## Configurar tu Nuevo Proyecto en Supabase (2 minutos)

1. Crea un proyecto nuevo en [supabase.com](https://supabase.com).
2. Abre **SQL Editor → New Query**, pega el contenido de [`supabase/migrations/001_storyboard_schema.sql`](supabase/migrations/001_storyboard_schema.sql) (o cópialo directamente desde el botón **Copiar SQL** dentro de la app) y ejecútalo.
3. En **Project Settings → API**, copia tu **Project URL** y tu **Anon / Publishable Key**.
4. Puedes conectar la app de dos formas:
   - **Desde la app**: pulsa el botón de sincronización en la barra superior (`Modo local`), activa **Local + Nube Supabase**, pega tu URL y Anon Key y pulsa **Probar conexión** y **Subir a Supabase**.
   - **Al compilar / ejecutar**:
     ```bash
     flutter run -d chrome \
       --dart-define=SUPABASE_URL=https://tu-proyecto.supabase.co \
       --dart-define=SUPABASE_ANON_KEY=tu-anon-key
     ```

## Comandos Útiles

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome        # Web
flutter run -d android       # Android (requiere permiso RECORD_AUDIO para grabar voz)
flutter build web --release  # Compilación web lista para publicar
```
