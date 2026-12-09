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
| `lib/interfaces/nexus/nexus_shell.dart` | Barra superior con el conmutador ▤ Manga / ▶ Anime, barra inferior de cinco destinos y un Navigator por universo. |
| `lib/interfaces/nexus/nexus_routes.dart` | Cómo abre Nexus sus fichas y, de Original, el reproductor, el lector y algunas pantallas de ajustes. |
| `lib/interfaces/nexus/anime/`, `manga/` | Inicio y ficha de cada universo. La ficha de manga comparte su lógica con Original (`lib/screens/manga_detail_logic.dart`). |
| `lib/interfaces/nexus/explore/` | Explorar de cada universo, con historial de búsqueda (`nexus_search_history.dart`). |
| `lib/interfaces/nexus/settings/` | Configuración por categorías. |
| `lib/interfaces/nexus/notices/` | Centro de avisos local: agregación (`nexusNotices`), registro de leídos (`NexusNoticeLedger`, en `app_records` → `nexus_notices`) y pantalla. |
| `lib/interfaces/nexus/library/`, `downloads/`, `profile/` | Biblioteca, Descargas y Perfil. |

Para añadir otra interfaz basta un valor nuevo en `InterfaceStyle`, su tarjeta en el selector y su rama en `InterfaceHost`.

## Diseño

- **Colores:** anime violeta `#A78BFA`, manga ámbar `#F2B66D`. Lo compartido (Descargas, Perfil) usa un neutro `#D8D8E0`. El estado sincronizado usa `#73C9A0`.
- **Temas:** Oscuro (grafito, `#101014`) y AMOLED (negro puro). El tema claro aparece como «no disponible»: Yoma no tiene tema claro.
- **Movimiento:** 150, 220 y 300 ms. Con «Reducir movimiento» del sistema, las transiciones se acortan y los esqueletos de carga dejan de latir.
- **Accesibilidad:** objetivos táctiles de 48 px y etiquetas semánticas, comprobados con las guías de Flutter (`androidTapTargetGuideline` y `labeledTapTargetGuideline`) en Inicio, Explorar, Descargas y Perfil. El diseño está probado a 360 px con el texto al 200 %, en un teléfono de 320 × 640 y en una tablet en horizontal (1280 × 800).
- **Rendimiento:** episodios, capítulos y resultados se construyen bajo demanda (`SliverList.builder` y `SliverGrid`). Las portadas pasan por la caché de miniaturas. Cada universo conserva su Navigator, y solo se construye la interfaz activa: Original no carga nada de Nexus. El controlador de YomaTV avisa cada 2 s mientras hay descargas; Inicio, Explorar, Biblioteca y Perfil lo escuchan con `NexusSelect` (`nexus_select.dart`) y solo se redibujan cuando cambian los datos que muestran.
- **Reproductor y lector:** son los de Original, con el mismo motor y controles. Toman el color del universo (violeta y ámbar) aunque se abran desde Descargas o Perfil, gracias a `NexusUniverseTheme`. Mientras están abiertos, la barra inferior se oculta.

## Qué hace cada sección

- **Inicio Anime:** portada con el estreno más reciente de YomaTV, continuar viendo con el tiempo restante, últimos episodios, lo que se emite hoy, anime en emisión y tus listas de MAL (viendo y por ver).
- **Inicio Manga:** portada editorial (lectura en curso o un título de la fuente), continuar leyendo, capítulos nuevos de tus favoritos, el catálogo de la fuente activa y populares.
- **Explorar:** buscador con historial y sugerencias, filtros en una hoja (anime: vista, orden, formato, temporada, año y género; manga: estado, tipo, género, favoritos y orden), chips para quitar cada filtro, cuadrícula o lista y carga continua.
- **Fichas:** anime con portada, puntuación de MAL, continuar, biblioteca, estado y puntuación, descargas, episodios (filtro, orden, selección, marcar), temporadas, similares e información. Manga con portada editorial, continuar, favoritos, descargas, estado de MAL, sinopsis, géneros y capítulos (sin leer, orden, selección, descarga).
- **Biblioteca:** «Mi anime» y «Mi manga», con búsqueda, filtros por estado (solo se ven los que tienen obras), orden (título, reciente, progreso), cuadrícula o lista, y el estado de sincronización con MAL de cada obra. El anime se edita desde una hoja (estado, puntuación, favorito, notas); el manga abre su estado de MAL.
- **Descargas:** las dos colas juntas (Todo, Anime o Manga), agrupadas en descargando, en cola, pausadas, fallidas y completadas, con pausar, reanudar, reintentar y borrar. Muestra el espacio usado por el anime y el libre del dispositivo.
- **Perfil:** cuenta de MAL, estadísticas, actividad de los últimos 7 días, panel de sincronización con «Sincronizar ahora», apariencia y el índice de la configuración.
- **Configuración:** Apariencia, Anime, Manga, Descargas, Cuenta y sincronización, Datos y almacenamiento, e Información. Usa los mismos valores que Original.
- **Avisos:** la campana de la barra superior muestra cuántos hay sin leer. Reúne los capítulos nuevos sin leer de tus favoritos, los episodios nuevos de lo que ves en MAL, las descargas terminadas o fallidas y los errores de sincronización con MAL. Tocar un aviso abre su ficha, Descargas o Perfil.

## Limitaciones

Lo que el spec pide y no está, con su motivo. Nada de esto se simula en la app: las secciones sin datos no se muestran.

### Se reutiliza de Original

El reproductor y el lector son los de Original, con su motor y sus controles. Algunas pantallas de ajustes también se abren tal cual desde la Configuración de Nexus: MyAnimeList, fuentes, almacenamiento, historial, estadísticas, automatización, y carpetas y archivos CBZ/ZIP. Lo mismo el historial y la caché de YomaTV.

### Faltan los datos

Ni tv.yoma.site ni las fuentes de manga dan estos datos, y esta fase no cambia el servidor:

- **Anime:** tendencias, próximos estrenos, mejor valorado, estudio, duración y miniaturas por episodio.
- **Manga:** autor y volúmenes en los listados, la fecha de cada capítulo, la puntuación de MAL y «obras completadas».
- **Explorar manga:** las fuentes solo buscan por título, así que los filtros se aplican a los resultados ya cargados, y la hoja lo indica. No hay filtros de autor, volúmenes ni puntuación.
- **Explorar anime:** el catálogo de YomaTV filtra por formato, temporada, año y género, y ordena por fecha, título o episodios. No ofrece filtros de estudio, duración, estado de emisión, puntuación ni popularidad, así que no aparecen.
- **Anime ↔ manga:** ninguna fuente dice qué manga adapta un anime, así que no hay acceso directo entre las dos fichas.
- **Similares (anime):** se buscan por nombre en el catálogo; YomaTV no da recomendaciones.
- **Calidad y subtítulos:** los fija cada servidor de vídeo; no hay ajuste para elegirlos.

### Fuera de esta fase

- Los avisos son solo locales: no hay notificaciones enviadas por un servidor. Los episodios nuevos son los de «Viendo» en MAL que revisa la tarea automática de Yoma. Las descargas de anime terminadas solo avisan si Nexus las vio en cola. Los avisos leídos se quitan a los 7 días.
- Los colores de Nexus son fijos: el acento configurable de Original no se aplica.
- No hay tema claro.
- Las estadísticas solo cuentan lo que se hizo en este teléfono. El tiempo visto no incluye lo importado de MAL, porque ese progreso no se vio aquí.
- La cola de anime no informa de la velocidad ni ofrece calidades, así que Descargas no las muestra.
