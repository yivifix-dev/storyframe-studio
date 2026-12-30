import 'package:uuid/uuid.dart';
import '../models/storyboard_models.dart';

class SeedData {
  static const _uuid = Uuid();

  static StoryboardProject createDemoProject() {
    final projId = _uuid.v4();

    final cElena = _uuid.v4();
    final cMateo = _uuid.v4();
    final cDrone = _uuid.v4();

    final lAvenida = _uuid.v4();
    final lAzotea = _uuid.v4();

    final pCapsula = _uuid.v4();
    final pComunicador = _uuid.v4();
    final pAbrigo = _uuid.v4();

    final ep1 = _uuid.v4();
    final ep2 = _uuid.v4();

    return StoryboardProject(
      id: projId,
      title: 'El Último Mensajero',
      subtitle: 'Miniserie Sci-Fi · Biblia y Episodios',
      visualStyle:
          'Cine futurista realista filmado en 35mm anamórfico, grano fino, estilo Blade Runner contenido, iluminación atmosférica húmeda con reflejos suaves.',
      colorPalette:
          'Grafito oscuro, acero frío, lluvia plateada y acentos azul cian brillante + ámbar cálido en contraluces.',
      globalConsistencyRules:
          'No alterar el rostro, peinado ni vestuario de los personajes entre escenas. Sin texto superpuesto, sin marcas de agua, sin deformaciones de manos ni objetos extraños no mencionados.',
      directorNotes:
          '• RITMO: Episodio 1 inicia pausado y aumenta la tensión en la escena 3.\n• CONTINUIDAD: La lluvia ligera y el asfalto húmedo se mantienen en todo el Ep. 1.\n• AUDIO: Zumbido grave cada vez que aparece el Dron K-9.',
      defaultAspectRatio: '16:9',
      characters: [
        StoryCharacter(
          id: cElena,
          projectId: projId,
          name: 'Elena',
          role: 'Protagonista · Mensajera',
          triggerTag: '@Elena_Ref',
          appearancePrompt:
              'Mujer latina de 28 años, cabello negro corto ondulado hasta la barbilla, cicatriz fina en la ceja izquierda, viste abrigo impermeable gris carbón de cuello alto, guantes tácticos negros sin dedos y mochila cruzada desgastada.',
          personalityNotes: 'Ágil, alerta, mirada decidida, habla poco.',
          colorHex: '#2563EB',
          sortOrder: 0,
        ),
        StoryCharacter(
          id: cMateo,
          projectId: projId,
          name: 'Mateo',
          role: 'Contacto en la Torre Norte',
          triggerTag: '@Mateo_Ref',
          appearancePrompt:
              'Hombre de 38 años, barba corta entrecana, gafas metálicas delgadas, chaqueta bomber verde oliva oscuro con cuello de lana y reloj analógico antiguo en la muñeca izquierda.',
          personalityNotes: 'Calculador, impaciente, siempre mirando el perímetro.',
          colorHex: '#D97706',
          sortOrder: 1,
        ),
        StoryCharacter(
          id: cDrone,
          projectId: projId,
          name: 'Dron K-9',
          role: 'Vigilante autónomo',
          triggerTag: '@DroneK9_Ref',
          appearancePrompt:
              'Dron esférico achatado de 70 cm de ancho en aluminio gris mate desgastado, dos rotores laterales silenciosos y un lente óptico central que emite un cono de luz azul cian.',
          personalityNotes: 'Silencioso, movimientos mecánicos precisos.',
          colorHex: '#DC2626',
          sortOrder: 2,
        ),
      ],
      locations: [
        StoryLocation(
          id: lAvenida,
          projectId: projId,
          name: 'Avenida Sector 4',
          triggerTag: '@Set_AvenidaSector4',
          visualDescription:
              'Avenida urbana estrecha con edificios brutalistas altos de concreto húmedo, letreros holográficos tenues a lo lejos, aceras mojadas con charcos reflectantes y niebla baja al fondo.',
          lightingMood:
              'Atardecer nublado azulado con reflejos cálidos de farolas lejanas y luz fría de neón.',
          sortOrder: 0,
        ),
        StoryLocation(
          id: lAzotea,
          projectId: projId,
          name: 'Azotea Torre Norte',
          triggerTag: '@Set_AzoteaTorre',
          visualDescription:
              'Techo amplio de concreto con ductos de ventilación metálicos, antenas de comunicación, baranda baja y horizonte de rascacielos iluminados a la distancia.',
          lightingMood:
              'Noche despejada con gran luna llena en contraluz, neblina tenue entre edificios y luz azulada ambiental.',
          sortOrder: 1,
        ),
      ],
      props: [
        StoryProp(
          id: pCapsula,
          projectId: projId,
          name: 'Cápsula Criogénica',
          triggerTag: '@Prop_CapsulaCian',
          visualDescription:
              'Cilindro metálico plateado de 25 cm con carcasa acanalada y una ventana de cristal central que pulsa con luz azul cian eléctrica.',
          sortOrder: 0,
        ),
        StoryProp(
          id: pComunicador,
          projectId: projId,
          name: 'Comunicador de muñeca',
          triggerTag: '@Prop_Comunicador',
          visualDescription:
              'Brazalete negro compacto con pantalla curva minimalista en ámbar que muestra una cuenta regresiva.',
          sortOrder: 1,
        ),
        StoryProp(
          id: pAbrigo,
          projectId: projId,
          name: 'Abrigo impermeable gris',
          triggerTag: '@Prop_AbrigoGris',
          visualDescription:
              'Abrigo largo gris carbón con gotas de lluvia visibles en los hombros y cuello alto levantado.',
          sortOrder: 2,
        ),
      ],
      episodes: [
        StoryEpisode(
          id: ep1,
          projectId: projId,
          episodeNumber: 1,
          title: 'La Entrega en el Sector 4',
          synopsis:
              'Elena cruza la avenida restringida llevando la cápsula mientras evade el rastreo del Dron K-9.',
          gridColumns: 3,
          scenes: [
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep1,
              projectId: projId,
              position: 0,
              title: 'Establecimiento — Avenida Sector 4',
              aspectRatio: '21:9',
              colSpan: 2,
              imageUrl: 'preset:streetWide',
              targetAiTool: 'Veo 3 / Flow (I2V)',
              imagePromptNotes:
                  'Composición simétrica de calle en perspectiva profunda; Elena en tercio izquierdo de cuerpo entero, Dron K-9 pequeño en el horizonte.',
              videoMotionNotes:
                  'Caminar fluido y realista; gotas finas cayendo en cámara normal; neblina desplazándose lentamente; sin deformar rostro ni perspectiva de edificios.',
              contextText:
                  'Plano general panorámico de la avenida desierta y húmeda. Elena camina decidida por la acera izquierda mientras el Dron K-9 flota a lo lejos.',
              narrativeScript:
                  'INICIO: La cámara abre centrada en la avenida mojada envuelta en neblina baja. DESARROLLO: Elena entra desde el tercio izquierdo caminando a paso firme con la cabeza semi-baja, mientras el Dron K-9 cruza lentamente el fondo. CIERRE: La cámara realiza un push-in suave hacia Elena.',
              dialogueText:
                  'ELENA (V.O.): "Dicen que nadie cruza el Sector 4 después del toque de queda."',
              continuityNote:
                  'Primera escena del episodio. Lluvia muy fina y asfalto reflectante.',
              negativePrompt:
                  'Sin multitudes, sin autos modernos brillantes, sin texto en pantalla.',
              locationId: lAvenida,
              shotType: 'Plano General (PG)',
              cameraMove: 'Push-in (Acercamiento)',
              lens: '24mm Anamórfico',
              transition: 'Corte directo',
              durationSec: 6.0,
              status: '2. Keyframe',
              characterIds: [cElena, cDrone],
              propIds: [pAbrigo],
            ),
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep1,
              projectId: projId,
              position: 1,
              title: 'Mirada decidida de Elena',
              aspectRatio: '1:1',
              colSpan: 1,
              imageUrl: 'preset:elenaCloseup',
              targetAiTool: 'Kling 2.x (Start→End)',
              imagePromptNotes:
                  'Retrato cinematográfico cerrado con bokeh suave de neones al fondo; piel natural con pequeñas gotas de lluvia.',
              videoMotionNotes:
                  'Micro-expresión sutil: parpadeo natural, ligero giro ocular a la derecha y tensión en la mandíbula; fondo estable sin distorsión.',
              contextText:
                  'Viñeta cuadrada en primer plano cerrado sobre el rostro de Elena. Escucha el zumbido del dron detrás y estrecha la mirada sin detenerse.',
              narrativeScript:
                  'INICIO: Rostro de Elena centrado en encuadre cuadrado, gotas sutiles en su abrigo gris. DESARROLLO: Al escuchar un zumbido grave detrás, sus ojos se desvían ligeramente a la derecha y frunce el ceño. CIERRE: Aprieta los labios y sigue avanzando.',
              dialogueText: 'ELENA: "Todavía no. Aguanta un poco más."',
              continuityNote:
                  'Misma iluminación azulada de atardecer en Avenida Sector 4 y mismo abrigo húmedo con cuello alto.',
              negativePrompt:
                  'No cambiar la cicatriz de la ceja izquierda ni el corte de cabello de Elena.',
              locationId: lAvenida,
              shotType: 'Primer Plano (PP)',
              cameraMove: 'Fijo',
              lens: '85mm',
              transition: 'Corte directo',
              durationSec: 4.0,
              status: '2. Keyframe',
              characterIds: [cElena],
              propIds: [pAbrigo],
            ),
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep1,
              projectId: projId,
              position: 2,
              title: 'Activación de la cápsula',
              aspectRatio: '3:4',
              colSpan: 1,
              imageUrl: 'preset:packageDetail',
              targetAiTool: 'Runway Gen-4 (I2V)',
              imagePromptNotes:
                  'Macro vertical centrado en las manos enguantadas sujetando la cápsula metálica; brillo cian reflejado en las gotas de agua.',
              videoMotionNotes:
                  'Dos pulsos rítmicos de luz azul cian desde el núcleo de cristal acompañados de un suave tilt ascendente de cámara.',
              contextText:
                  'Viñeta vertical en plano detalle: las manos enguantadas de Elena sostienen la cápsula criogénica cuyo núcleo azul parpadea.',
              narrativeScript:
                  'INICIO: Las manos de Elena con guantes tácticos negros sacan ligeramente la cápsula del interior del abrigo. DESARROLLO: El núcleo de cristal azul cian emite dos pulsos luminosos que iluminan sus dedos. CIERRE: La cámara sube en tilt corto siguiendo el destello.',
              dialogueText: '(SFX: Pulso electromagnético ascendente)',
              continuityNote:
                  'Continuidad exacta con los guantes tácticos sin dedos y abrigo gris carbón de Elena en la avenida húmeda.',
              negativePrompt:
                  'Manos anatómicas correctas con 5 dedos; no transformar la cápsula en teléfono ni arma.',
              locationId: lAvenida,
              shotType: 'Plano Detalle (PD)',
              cameraMove: 'Tilt Up / Down',
              lens: '50mm Macro',
              transition: 'Corte en acción',
              durationSec: 4.0,
              status: '1. Guión',
              characterIds: [cElena],
              propIds: [pCapsula, pComunicador],
            ),
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep1,
              projectId: projId,
              position: 3,
              title: 'Escaneo del Dron K-9',
              aspectRatio: '16:9',
              colSpan: 1,
              imageUrl: 'preset:droneScan',
              targetAiTool: 'Veo 3 / Flow (I2V)',
              imagePromptNotes:
                  'Dron suspendido en centro-superior del callejón proyectando haz volumétrico cian nítido sobre pavimento mojado.',
              videoMotionNotes:
                  'Descenso controlado del dron con leve balanceo mecánico; el cono de luz barre de izquierda a derecha y se congela al final.',
              contextText:
                  'El Dron K-9 desciende por el callejón desplegando su cono de escaneo azul cian sobre el pavimento mojado.',
              narrativeScript:
                  'INICIO: El Dron K-9 desciende desde la parte superior del encuadre con rotores silenciosos. DESARROLLO: Su lente central gira hacia abajo y proyecta un haz volumétrico azul cian que barre de izquierda a derecha el suelo mojado. CIERRE: El haz se detiene bruscamente al detectar calor.',
              dialogueText:
                  'DRON K-9 (voz sintética): "Anomalía térmica detectada. Iniciando rastreo."',
              continuityNote:
                  'Misma Avenida Sector 4 y lluvia tenue; la luz azul del dron refleja en los charcos del suelo.',
              negativePrompt:
                  'Sin alas de avión ni patas; mantener forma esférica achatada gris mate.',
              locationId: lAvenida,
              shotType: 'Plano Medio (PM)',
              cameraMove: 'Paneo Izq → Der',
              lens: '35mm',
              transition: 'Barrido (Whip pan)',
              durationSec: 5.0,
              status: '1. Guión',
              characterIds: [cDrone],
              propIds: const [],
            ),
          ],
        ),
        StoryEpisode(
          id: ep2,
          projectId: projId,
          episodeNumber: 2,
          title: 'El Salto de la Torre Norte',
          synopsis:
              'Elena llega a la azotea para reunirse con Mateo, pero la señal de los drones los obliga a escapar.',
          gridColumns: 3,
          scenes: [
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep2,
              projectId: projId,
              position: 0,
              title: 'Encuentro con Mateo en la azotea',
              aspectRatio: '16:9',
              colSpan: 1,
              imageUrl: 'preset:mateoMeet',
              targetAiTool: 'Kling 2.x (Start→End)',
              imagePromptNotes:
                  'Plano sobre el hombro izquierdo de Elena desenfocado en primer término; Mateo nítido a la derecha con rascacielos nocturnos detrás.',
              videoMotionNotes:
                  'Viento moviendo suavemente el cabello de Elena y el cuello de lana de Mateo; Mateo da un paso y extiende la mano derecha con naturalidad.',
              contextText:
                  'Plano sobre el hombro de Elena. Mateo espera junto a la cornisa y extiende la mano pidiendo la cápsula con urgencia.',
              narrativeScript:
                  'INICIO: Encuadre sobre el hombro izquierdo de Elena enfocando a Mateo frente a los rascacielos nocturnos. DESARROLLO: Mateo da un paso adelante, mira su reloj y extiende la mano derecha hacia la cápsula. CIERRE: Ambos giran levemente la vista al oír sirenas lejanas.',
              dialogueText:
                  'MATEO: "¿La trajiste intacta? Tenemos menos de treinta segundos."',
              continuityNote:
                  'Elena mantiene su abrigo gris carbón y lleva la cápsula azul cian; cambio de locación a la Azotea Torre Norte de noche.',
              negativePrompt:
                  'Mantener chaqueta bomber oliva y gafas metálicas de Mateo sin cambios.',
              locationId: lAzotea,
              shotType: 'Plano Americano (PA)',
              cameraMove: 'Fijo',
              lens: '50mm',
              transition: 'Corte directo',
              durationSec: 5.5,
              status: '1. Guión',
              characterIds: [cElena, cMateo],
              propIds: [pCapsula, pComunicador],
            ),
            StoryScene(
              id: _uuid.v4(),
              episodeId: ep2,
              projectId: projId,
              position: 1,
              title: 'Salto entre edificios — Clímax',
              aspectRatio: '21:9',
              colSpan: 2,
              imageUrl: 'preset:rooftopEscape',
              targetAiTool: 'Veo 3 / Flow (I2V)',
              imagePromptNotes:
                  'Encuadre panorámico 21:9 con dos bordes de edificios separados por abismo urbano y enorme luna llena centrada en contraluz.',
              videoMotionNotes:
                  'Carrera y salto atlético con gravedad realista (sin flotar); abrigo ondeando con el impulso; cámara en tracking lateral suave.',
              contextText:
                  'Viñeta panorámica amplia: Elena toma impulso y salta al edificio contiguo recortada contra la luna llena mientras la cámara la acompaña lateralmente.',
              narrativeScript:
                  'INICIO: Elena corre por la azotea de concreto hacia el borde izquierdo. DESARROLLO: Salta al vacío con el abrigo ondeando detrás de ella, recortada en silueta heroica frente a la enorme luna llena. CIERRE: La cámara en tracking lateral la acompaña hasta aterrizar en el techo vecino.',
              dialogueText:
                  'ELENA: "¡Nos vemos en la estación subterránea!"',
              continuityNote:
                  'Misma Azotea Torre Norte, noche con luna llena en contraluz y abrigo largo gris carbón ondeando.',
              negativePrompt:
                  'Movimiento físico realista de salto, sin volar ni flotar artificialmente.',
              locationId: lAzotea,
              shotType: 'Plano General (PG)',
              cameraMove: 'Tracking / Seguimiento',
              lens: '24mm Anamórfico',
              transition: 'Fundido a negro',
              durationSec: 6.0,
              status: '1. Guión',
              characterIds: [cElena],
              propIds: [pAbrigo, pCapsula],
            ),
          ],
        ),
      ],
    );
  }

  static StoryboardProject createBlankProject({String title = 'Nuevo Proyecto'}) {
    final projId = _uuid.v4();
    final epId = _uuid.v4();
    final charId = _uuid.v4();
    final locId = _uuid.v4();

    return StoryboardProject(
      id: projId,
      title: title,
      subtitle: 'Proyecto personal de Storyboard',
      visualStyle: 'Cine realista 35mm, iluminación natural equilibrada',
      colorPalette: 'Tonos neutros con acento principal definido',
      globalConsistencyRules:
          'Mantener rostro, peinado, vestuario y escenario constantes entre planos. Sin texto en pantalla.',
      defaultAspectRatio: '16:9',
      characters: [
        StoryCharacter(
          id: charId,
          projectId: projId,
          name: 'Protagonista',
          role: 'Personaje principal',
          appearancePrompt:
              'Describe edad, rostro, peinado y vestuario exacto que nunca debe cambiar...',
          colorHex: '#2563EB',
        ),
      ],
      locations: [
        StoryLocation(
          id: locId,
          projectId: projId,
          name: 'Escenario Principal',
          visualDescription: 'Describe el espacio, arquitectura, fondo y clima...',
          lightingMood: 'Luz natural de tarde',
        ),
      ],
      props: const [],
      episodes: [
        StoryEpisode(
          id: epId,
          projectId: projId,
          episodeNumber: 1,
          title: 'Episodio 1',
          synopsis: 'Sinopsis inicial del episodio...',
          scenes: [
            StoryScene(
              id: _uuid.v4(),
              episodeId: epId,
              projectId: projId,
              position: 0,
              title: 'Escena inicial',
              aspectRatio: '16:9',
              colSpan: 1,
              contextText: 'Describe visualmente lo que ocurre en esta escena...',
              narrativeScript: 'INICIO: ... DESARROLLO: ... CIERRE: ...',
              locationId: locId,
              characterIds: [charId],
              durationSec: 5.0,
            ),
          ],
        ),
      ],
    );
  }
}
