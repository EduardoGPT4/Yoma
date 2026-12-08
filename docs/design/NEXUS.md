# Interfaz Nexus

Nexus es la segunda interfaz de Yoma. Convive con la de siempre, que ahora se llama **Original** y sigue siendo la predeterminada. Las dos usan los mismos datos, servicios y sesión de MyAnimeList; solo cambia la presentación.

## Cómo se elige

Configuración → Apariencia → **Estilo de interfaz**. Hay dos tarjetas con una vista previa. El cambio se aplica al momento, sin reiniciar, y se recuerda al volver a abrir la app (`interface_style_v1` en SharedPreferences).

Cambiar de interfaz no cierra la sesión de MAL, no corta descargas (las de anime son nativas y las de manga viven en `DownloadQueueProvider`) y no vuelve a descargar el catálogo de YomaTV: el controlador de anime vive en `InterfaceHost` y lo comparten las dos interfaces.

## Estructura

| Ruta | Contenido |
|---|---|
| `lib/interfaces/interface_preferences.dart` | Interfaz elegida, tema de Nexus (Oscuro/AMOLED) y último universo. |
| `lib/interfaces/interface_host.dart` | Dibuja Original (`YomaShell`) o Nexus (`NexusShell`) y guarda el controlador de YomaTV compartido. |
| `lib/interfaces/interface_style_picker.dart` | Las tarjetas del selector, que se usan en las dos interfaces. |
| `lib/interfaces/nexus/design/` | Tokens (`nexus_tokens.dart`), tema (`nexus_theme.dart`) y componentes (`nexus_components.dart`). |
| `lib/interfaces/nexus/nexus_shell.dart` | Barra superior con el conmutador ▶ Anime / ▤ Manga, barra inferior de cinco destinos y un Navigator por universo. |
| `lib/interfaces/nexus/nexus_routes.dart` | Cómo abre Nexus las fichas, el reproductor, el lector y los ajustes que reutiliza de Original. |
| `lib/interfaces/nexus/anime/`, `manga/` | Inicio de cada universo. |
| `lib/interfaces/nexus/library/`, `downloads/`, `profile/` | Biblioteca, Descargas y Perfil. |

Para añadir otra interfaz basta un valor nuevo en `InterfaceStyle`, su tarjeta en el selector y su rama en `InterfaceHost`.

## Diseño

- **Colores:** anime violeta `#A78BFA`, manga ámbar `#F2B66D`. Lo compartido (Descargas, Perfil) usa un neutro `#D8D8E0`. El estado sincronizado usa `#73C9A0`.
- **Temas:** Oscuro (grafito, `#101014`) y AMOLED (negro puro). El tema claro aparece como «no disponible»: Yoma no tiene tema claro.
- **Movimiento:** 150, 220 y 300 ms. Con «Reducir movimiento» del sistema, las transiciones se acortan y los esqueletos de carga dejan de latir.
- **Accesibilidad:** objetivos táctiles de 48 px, etiquetas semánticas en el conmutador y en las tarjetas, y diseño probado a 360 px con el texto al 200 %.

## Qué hace cada sección

- **Inicio Anime:** portada con el estreno más reciente de YomaTV, continuar viendo con el tiempo restante, últimos episodios, lo que se emite hoy, anime en emisión y tus listas de MAL (viendo y por ver).
- **Inicio Manga:** portada editorial (lectura en curso o un título de la fuente), continuar leyendo, capítulos nuevos de tus favoritos, el catálogo de la fuente activa y populares.
- **Explorar:** el catálogo de anime y el de manga de Original, con el color del universo.
- **Biblioteca:** «Mi anime» y «Mi manga», con búsqueda, filtros por estado (solo se ven los que tienen obras), orden (título, reciente, progreso), cuadrícula o lista, y el estado de sincronización con MAL de cada obra. El anime se edita desde una hoja (estado, puntuación, favorito, notas); el manga abre su estado de MAL.
- **Descargas:** las dos colas juntas (Todo, Anime o Manga), agrupadas en descargando, en cola, pausadas, fallidas y completadas, con pausar, reanudar, reintentar y borrar. Muestra el espacio usado por el anime y el libre del dispositivo.
- **Perfil:** cuenta de MAL, estadísticas, actividad de los últimos 7 días, panel de sincronización con «Sincronizar ahora», apariencia y accesos a los ajustes.

## Limitaciones (fase 1)

Lo que el spec pide y no está, con su motivo. Nada de esto se simula en la app: las secciones sin datos no se muestran.

### Se reutiliza de Original

Explorar, las fichas de anime y manga, el reproductor, el lector y los ajustes detallados (anime, lector, descargas, datos) son las pantallas de Original, con el color del universo. El reproductor y el lector mantienen su motor y sus controles.

### Faltan los datos

Ni tv.yoma.site ni las fuentes de manga dan estos datos, y esta fase no cambia el servidor:

- **Anime:** tendencias, próximos estrenos, mejor valorado, estudio, duración y miniaturas por episodio.
- **Manga:** autor y volúmenes en los listados, la puntuación de MAL y «obras completadas».

### Fuera de esta fase

- No hay centro de notificaciones: los avisos siguen siendo los de Original.
- Los colores de Nexus son fijos: el acento configurable de Original no se aplica.
- No hay tema claro.
- Las estadísticas solo cuentan lo que se hizo en este teléfono. El tiempo visto no incluye lo importado de MAL, porque ese progreso no se vio aquí.
- La cola de anime no informa de la velocidad ni ofrece calidades, así que Descargas no las muestra.
