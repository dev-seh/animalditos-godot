# Niveles de ERROR 404: mapa, cámara y feel

Documento de diseño para corregir. Nada de esto está en el código todavía: cuando lo apruebes,
cada ficha pasa a los bloques `map`, `camera`, `feel` y `viaje` de `data/levels.json`.

**Idea central (revisión 2):** el disco es un viaje cibernético, no una ciudad. Arranca en el barrio
real, el barrio se va corrompiendo y se vuelve digital y psicodélico. El viaje toca fondo en el
universo del Inspector Cobani y, cuando le ganás, se va: los dos últimos temas son la bajada de vuelta a casa.
Los giros, la escena (day/dusk/night/psico) y los textos ya existen y no se tocan acá.

---

## 1. Métricas del jugador (sacadas de `resources/characters/*.tres` y `player.gd`)

- Velocidades: Seh camina a 2.6, corre a 5.8 y sprinta a 9.2 m/s. Briz: 2.5, 5.5 y 8.2 m/s.
  Aceleración 30 m/s², así que llega a velocidad tope en unos 0.3 s.
- Pasito: 1.4 × sprint (+0.06 por marcha) durante 0.22 s, unos 3 m de arranque. El ritmo como núcleo (manotazo en el beat, marchas, imán): ver `docs/ritmo.md`.
- Polis: persiguen a 6.2 m/s, +0.35 por estrella, y "laten" con el beat (0.8 a 1.8×, con promedio 1).
  Ven hasta 17 m con 100° de campo visual.
- A los BPM del disco (80 a 103), Seh sprinta **5.4 a 6.9 m por beat** y el poli corre **3.6 a 4.7 m por beat**.
- Hoy un bloque mide 45 m (30 de manzana + 15 de calle). Eso es **7 a 8 beats de sprint, o sea 2 compases**.
  Coincide bien con la música, así que lo tomo como regla:
  - **1 cuadra = 2 compases de sprint.** Las frases de 8 compases dan para 4 cuadras.
  - Calles angostas (pasillos): 7 a 8 m, unos 1.5 beats de ancho. Alcanza para esquivar a un poli, no a dos.
  - Entre el último cogollo y la parada: 2 a 4 cuadras como máximo, para que llegues al final del tema.

## 2. Reglas de cámara (camera-systems)

- **Lo que ves adelante tiene que ser al menos la vista del poli (17 m) más un beat de sprint (6 m): 23 m.**
  Si no, te ve antes de que lo veas vos, y eso es injusto.
- El seguimiento ya usa `1 - exp(-rate·dt)`, que no depende de los FPS. Se mantiene.
- A sumar en todos los presets: **deadzone** chica (1.5 m) para que no tiemble con cada paso,
  **look-ahead suavizado** (hoy salta cuando cambiás de dirección) y **límites**: que la vista
  se frene en el borde del mapa en vez de mostrar el vacío.
- Al reaparecer o cambiar de preset: corte o transición de 0.5 s, nunca un latigazo.
- "Reducir movimiento" apaga el giro en el beat, el temblor y los kicks de FOV en todos los presets.

### Presets (lo que se ve adelante y atrás del jugador)

- **clasica**: la actual. Distancia 17, inclinación 55°, FOV 75. Ves 34 m adelante y 10 m atrás.
- **alta**: distancia 24, 70°, FOV 70. Ves 24 m adelante y 14 m atrás. Es para leer el mapa (zonas, laberinto).
- **baja**: distancia 12, 42°, FOV 72. Se ve el horizonte, todo queda más grande y más cerca. Da tensión y sirve de noche.
- **lejana**: distancia 26, 50°, FOV 60, suavizado lento (3). Ves 38 m adelante. Para los temas calmos.
- **riel**: distancia 18, 45°, FOV 70, con la cámara girada 90° para mirar la avenida de costado y un look-ahead largo (0.6). Ves unos 59 m sobre el eje de la avenida.
- **arena**: distancia 20, 62°, FOV 72. Encuadra al jugador y al jefe juntos: la distancia crece con la separación, hasta 30 como máximo.
- **psico**: no es un preset aparte sino una capa que va encima de cualquiera, y crece con el `viaje` del tema (ver sección 4).
  Cuando el viaje está al máximo, la cámara gira ±6° de un lado al otro en cada compás y el FOV respira con el tema.
  Con el viaje en 0 no hace nada.

## 3. Reglas de feel (game-feel)

Tres niveles de impacto, que se disparan siempre desde un solo `feedback(tier)`:

- **chico** (cogollo, pasito bueno): trauma 0.1 a 0.2, sin hit-stop, un poco de squash.
- **medio** (pasito perfecto, humo que aturde, entrega, te ven): trauma 0.3 a 0.5, hit-stop de 0.05 s, flash suave.
- **grande** (golpe al jefe, te agarran, se abre la parada): trauma 0.7 a 1.0, hit-stop de 0.12 s, zoom.

Además:

- El hit-stop se mide en tiempo real y sólo lo devuelve la última llamada (que no quede trabado).
  Nunca más de 0.15 s y nunca en los pasitos comunes: con el beat corriendo, frenar la imagen
  de más desfasa el ritmo.
- Squash y stretch al hacer el pasito (1.15 × 0.88, vuelve con easing back) y al aterrizar del hop (Lowrider).
- **Glitch como impacto.** En los impactos medios y grandes, además del temblor hay un corte
  de glitch de 1 a 3 frames (aberración cromática y un desplazamiento de franjas). Su fuerza
  crece con el viaje: en el barrio casi no se nota y en el Cobani-verso es protagonista.
  "Reducir destellos" lo apaga.
- Cada tema define `pulse` (cuánto late la cámara en el compás, de 0 a 1.5) y `trauma_scale`.
- Flashes brillantes: tres por segundo como máximo, y "reducir destellos" los cambia por un tinte.
- Premia y no castiga: el feel fuerte va en los aciertos. Fallar el beat no tiembla ni frena.

## 4. El viaje: de barrio a cyberspace y vuelta

Cada tema tiene un valor `viaje` de 0 a 1 que maneja todo lo visual a la vez:

- **El piso:** asfalto real (0), con grilla de neón por debajo (0.5) o puro vacío con grilla luminosa (1).
- **Las manzanas:** casas reales (0), casas con contorno de neón y wireframe (0.5) o bloques flotantes de luz, cristal o polígonos (1).
- **El cielo:** cielo del barrio (0), cielo con píxeles muertos (0.5) o espacio con fractales y estrellas que laten (1).
- **La paleta:** natural (0), saturada (0.5) o neón con los colores girando al compás (1).
- **El glitch:** bordes que fallan de vez en cuando (0), franjas en el beat (0.5) o el mundo entero respirando con el tema (1).
- **La capa psico de la cámara:** de nada (0) a giro y FOV respirando (1).

La geometría de abajo sigue siendo la misma grilla de bloques, así que las métricas
(1 cuadra = 2 compases) y los polis no cambian. Lo que cambia es la piel. El barrio real
(los FBX que ya están) sólo se usa entero al principio y al final.

Curva del viaje a lo largo del disco:

- **1 a 9 (lado A, la corrupción):** de 0.2 a 0.6. El barrio ya arranca un poco digital y se va rompiendo de a poco.
- **10 (Piú Avanti, el portal):** 0.8. Se cruza del todo al otro lado.
- **11 a 16 (lado B, adentro de la red):** de 0.7 a 0.95. Son espacios abstractos.
- **17 (Inspector Cobani):** 1.0. Es el fondo del viaje, su universo.
- **18 (Lowrider, la vuelta a casa):** baja de 0.6 a 0 a medida que avanzás por el camino (según dónde estás, no según el tiempo). El viaje se va.
- **19 (El Tiempo Pasa):** 0, con algún eco que se apaga. Ya estás en casa.

## 5. Mapas base (la misma grilla con otra piel)

- **barrio**: grilla de N × N con las casas reales. Sólo para los temas 1, 2 y 19 (en 1 y 2 con una grilla de neón tenue debajo del asfalto).
- **autopista de datos** (era "avenida"): 1 o 2 bloques de ancho por 6 a 9 de largo, sobre una pista de luz con flechas que corren al beat.
- **circuito** (era "pasillos"): calles de 7 a 8 m como pistas de una placa madre, y las manzanas son chips.
  Tiene tramos cerrados por "componentes" y nunca te encierra.
- **laberinto de código**: grilla de 5 × 5 con paredes de caracteres que caen. Hay un camino garantizado y 2 o 3 atajos.
- **mandala** (era "rotonda"): un anillo alrededor de un centro fractal que gira lento, con radiales.
- **bazar de neón** (era "feria"): filas de puestos hechos de luz y hologramas.
- **orilla del vacío** (era "costanera"): un borde del mapa da al espacio. El paseo es una pasarela flotante.
- **llanura de píxeles** (era "campo"): bloques ralos, el piso es una grilla infinita y casi no hay dónde esconderse.
- **Cobani-verso**: una arena circular que es una placa de inspector gigante, con columnas-sirena rojas y azules y un ojo en el cielo.

En todos: chequeo headless de que el spawn llega a cada cogollo y a cada parada.
Los objetos abstractos se hacen con primitivas y shaders, sin modelos nuevos.

---

## 6. Fichas por tema

Formato: **Mundo** (qué es este lugar en el viaje) · **Mapa** · **Cámara** · **Feel** · **Recorrido**.

### Lado A: el barrio se corrompe

**1. Temporada de Caza** (90 BPM, 2:23, giro tutorial, día, viaje 0.2)
- Mundo: el barrio, pero ya un poco digital. Debajo del asfalto se ve una grilla de neón tenue que late
  con el beat, hay píxeles muertos en el cielo y la parada es un holograma. Algo anda raro desde el arranque.
- Mapa: barrio de 3 × 3. La parada se ve desde el spawn.
- Cámara: clasica. Feel: pulse 1.0, el pasito con un squash bien marcado.
- Recorrido: primeros 8 compases sin polis (enseñar), después uno solo y al final dos.

**2. N.D.S.** (87 BPM, 3:06, giro noche, viaje 0.15)
- Mundo: el barrio de noche. Los faroles ya son de neón, con líneas de escaneo, y en las sombras se ven píxeles.
- Mapa: barrio de 4 × 4 con calles de 8 m. Hay un farol en cada esquina, que es el peligro del giro.
- Cámara: baja. Feel: pulse 0.6. El farol en el beat es un tinte, no un destello.
- Recorrido: el centro está oscuro y es seguro. La parada queda en el borde más iluminado.

**3. Galletita Tropicana** (88 BPM, 1:51, giro cadena, viaje 0.2)
- Mundo: una feria que ya es medio holograma.
- Mapa: bazar de neón de 4 × 4. Las cadenas de 3 cogollos caen en los pasillos.
- Cámara: clasica a 60°. Feel: pulse 1.2. Cada cogollo de la cadena sube el tono; el tercero es de impacto medio.
- Recorrido: es el tema más corto, así que sube rápido y no tiene descanso largo.

**4. ¿Qué está bien qué está mal?** (103 BPM, 3:01, giro elección, viaje 0.3)
- Mundo: el barrio se parte en dos versiones, una analógica y cálida y otra digital y fría.
- Mapa: barrio de un lado y circuito del otro, separados por una autopista de datos. Cada lado tiene su parada.
- Cámara: clasica. Cuando aparecen las dos paradas se abre a lejana durante 2 compases para mostrarlas.
- Feel: pulse 1.0. Al elegir: impacto grande y la imagen congelada un instante.
- Recorrido: la primera mitad en el centro y la segunda empujando hacia un lado.

**5. Postdata** (89 BPM, 2:37, giro entregas, viaje 0.3)
- Mundo: las cartas son paquetes de datos y el buzón es un nodo que los "envía".
- Mapa: barrio con media ciudad en wireframe. Los buzones están en esquinas opuestas.
- Cámara: clasica. Feel: pulse 0.9. Entregar es impacto medio y el paquete sale disparado como un rayo hacia el cielo.
- Recorrido: se va y se vuelve, de 4 a 6 compases por viaje.

**6. Antivirulana** (94 BPM, 2:51, giro infección, viaje 0.4)
- Mundo: el virus es literal, código corrupto que se esparce en el suelo.
- Mapa: mandala, con las zonas naciendo en el centro fractal.
- Cámara: alta. Feel: pulse 0.8. Las zonas laten en el compás; pisarlas da un tirón de glitch.
- Recorrido: el centro se cierra y empuja la persecución hacia el anillo.

**7. Dr. Pepa** (97 BPM, 1:48, giro jefe, viaje 0.45)
- Mundo: el primer guardián del sistema, un jefe medio digital.
- Mapa: mandala chico de 3 × 3 con columnas de glitch que cortan la vista.
- Cámara: arena. Feel: pulse 1.3, trauma 1.2. Golpe en el beat: impacto grande con glitch fuerte.
- Recorrido: el jefe entra a los 4 compases y la parada abre cuando cae.

**8. Alto Rancio** (98 BPM, 3:55, giro olfato, viaje 0.5)
- Mundo: el olor es un rastro de datos visible, una estela de partículas que deja tu personaje.
- Mapa: circuito de 5 × 5, grande.
- Cámara: clasica con look-ahead largo (0.55). Feel: pulse 0.9. El pulso del olfato es una onda en el piso.
- Recorrido: es largo, así que lleva 2 descansos claros antes del final.

**9. Gloria** (95 BPM, 3:06, cierre del lado A, viaje 0.6)
- Mundo: una autopista de datos con un público de siluetas luminosas. Al final el barrio se desarma.
- Mapa: autopista de 2 × 8, con la parada al final.
- Cámara: riel. Feel: pulse 1.4, trauma 1.0. Es el máximo bardo del lado A.
- Recorrido: un crescendo largo. Al ganar, el piso se rompe en píxeles y caés al 10.

### Interludio: el portal

**10. Piú Avanti** (91 BPM, 1:37, sin polis, viaje 0.8)
- Mundo: la caída entre los dos lados. Es puro color y geometría.
- Mapa: llanura de píxeles con objetos flotando.
- Cámara: clasica con la capa psico al máximo. Feel: pulse 1.5 y nada de temblor.
- Recorrido: un solo arco. Es el descanso del disco.

### Lado B: adentro de la red

**11. Modo Zen-cillo** (93 BPM, 2:46, giro zen, viaje 0.7)
- Mundo: una pasarela flotante sobre el espacio. Es calma digital.
- Mapa: orilla del vacío. Cámara: lejana.
- Feel: pulse 0.5, trauma 0.4. La recompensa es la claridad.
- Recorrido: plano a propósito, con picos chicos.

**12. La Cosa Verde Seca** (89 BPM, 3:33, giro seca, viaje 0.75)
- Mundo: un desierto de píxeles desaturado. Cuando termina la seca, vuelve el color.
- Mapa: llanura de píxeles de 5 × 5. Cámara: alta.
- Feel: pulse 0.8, con el pulso apagado durante la seca y la saturación explotando al final.
- Recorrido: la seca es el pico y la lluvia de cogollos es la recompensa.

**13. El que Adivina** (94 BPM, 2:49, giro adivina, viaje 0.85)
- Mundo: el laberinto del sistema, con paredes de código que caen.
- Mapa: laberinto de código de 5 × 5. Cámara: alta, a 72° en los cruces.
- Feel: pulse 0.9. Acertar es impacto medio.
- Recorrido: los atajos se abren a mitad del tema.

**14. Alhajas** (89 BPM, 2:09, giro botín, viaje 0.85)
- Mundo: un palacio de cristal poligonal, con las alhajas como gemas que brillan.
- Mapa: barrio de 4 × 4 con manzanas grandes de cristal.
- Cámara: baja, que se acerca cuanto más botín llevás (de 12 a 10).
- Feel: pulse 1.0. Cada alhaja suma un squash más pesado.
- Recorrido: cargarse y después rajar.

**15. El Velón** (84 BPM, 3:53, giro vela, viaje 0.9)
- Mundo: la oscuridad de la red. La única luz es una llama analógica, cálida y real, en el vacío digital.
- Mapa: circuito de 4 × 4 con calles de 7 m, muy oscuro.
- Cámara: baja, con la vista limitada por la vela. Feel: pulse 0.7, con la llama temblando en el beat.
- Recorrido: los repuestos de vela son los descansos.

**16. 1MG** (80 BPM, 4:15, giro maratón, viaje 0.95)
- Mundo: un bucle de datos infinito, la antesala de Cobani. En cada vuelta aparecen más sirenas en el horizonte.
- Mapa: autopista en anillo de 2 × 6, cerrada sobre sí misma.
- Cámara: riel siguiendo la curva. Feel: pulse 1.0 y constante.
- Recorrido: vueltas, con un obstáculo nuevo en cada una.

**17. Inspector Cobani** (88 BPM, 2:36, giro jefe, viaje 1.0, el fondo del viaje)
- Mundo: el **Cobani-verso**, su universo. Todo es su placa, sus sirenas y su ojo en el cielo.
  El mundo late con él: cuando el radar pega, el universo entero se tiñe de rojo y azul.
- Mapa: Cobani-verso, una arena circular con calles de 10 m y columnas-sirena.
- Cámara: arena (hasta 26 de distancia) con la capa psico al máximo.
- Feel: pulse 1.3, trauma 1.3, glitch al máximo. Cada golpe es impacto grande.
- **Al ganar, el universo colapsa:** hit-stop, todo se rompe en píxeles hacia afuera, flash
  (a un tinte si está "reducir destellos") y silencio de un compás antes del outro. Es el clímax del disco.
- Recorrido: 5 golpes, radar en cada compás.

### La bajada: el viaje se va

**18. Lowrider** (100 BPM, 3:20, persecución en autos, viaje de 0.6 a 0): la vuelta a casa
- Mundo: escapás de los restos del Cobani-verso en un lowrider. Cuanto más cerca de casa,
  más se apaga el viaje: la autopista de datos se vuelve asfalto, el neón se va y aparecen las casas reales.
  Termina cuando entrás al garaje de casa.
- Mecánica: **manejás**. Es un auto arcade, no una simulación: acelera, frena y dobla derrapando.
  Lo persiguen patrulleros (la escala de estrellas sigue igual, pero cada estrella suma autos).
  - El **sprint en el beat es el hop**: el lowrider salta, y en el aire pasa por encima de los
    pinches del piso y de un patrullero cruzado. Fuera de tempo es turbo común.
  - El **humo sale del caño de escape**: tirar humo en el beat deja una nube que ciega a los patrulleros que pasan por ella.
  - Los cogollos se juntan pasando por encima. Te agarran si un patrullero te encierra (el auto
    queda trabado 1 compás contra autos), no con el primer toque.
- Métricas: a 18 m/s y 100 BPM son **11 m por beat**, así que una cuadra de 45 m es 1 compás.
  El camino a casa mide 8 a 10 cuadras de largo.
- Mapa: autopista de 3 × 10 con calles de 20 m y curvas en S. La salida (Cobani-verso roto) está en una punta y casa en la otra.
  Hay atajos por baldíos y rampas para los hops.
- Cámara: **persecucion**, un preset nuevo (distancia 22, 48°, FOV 72, look-ahead 0.5). Ves 62 m
  adelante, que cubre la vista del patrullero (26 m) más un beat de auto (11 m).
  La capa psico baja junto con el viaje.
- Feel: pulse 1.2. Hop: la cámara sube 0.4 m y la suspensión se estira y se aplasta al caer
  (trauma 0.3). Choque contra un patrullero: impacto medio. Entrar al garaje: impacto grande con
  freno de mano, y la música queda sola.
- Recorrido: la primera mitad es persecución dura en lo digital; la segunda, cuando el neón se apaga,
  los patrulleros se van quedando y es crucero hasta casa.

**19. El Tiempo Pasa** (89 BPM, 4:56, epílogo, sin polis, viaje 0)
- Mundo: ya estás en casa, en el barrio real, atardeciendo. Quedan ecos del viaje (píxeles sueltos,
  algún holograma de un tema anterior) que se van apagando uno por uno mientras pasás.
- Mapa: barrio, empezando en el garaje donde terminó Lowrider. Es un paseo a pie por el barrio sin polis.
- Cámara: lejana, que se aleja hasta 40 en los últimos 8 compases.
- Feel: pulse de 0.7 a 0. El último beat no tiene ningún efecto, sólo el barrio.
- Recorrido: la despedida, sin pico.

---

## 7. Decidido (2026-12-20)

- Lowrider es la vuelta a casa y se juega como persecución en autos. El Tiempo Pasa es el epílogo, ya en casa.
- El tema 1 ya arranca un poco digital (viaje 0.2).
- La cámara baja queda para los temas oscuros (2, 14 y 15).
- Los textos de intro, outro y objetivo de `levels.json` se reescriben para acompañar el viaje.

## 8. Ojo: Lowrider en autos es el trabajo más grande

Necesita un controlador de auto para el jugador y patrulleros que persigan (hoy `PatrolCar` sólo
sigue un circuito fijo). Los modelos ya están en `assets/vehicles` (el cabrio o el sedan, rebajado, como lowrider).
Propongo hacerlo último, después de que los otros 18 temas tengan su mapa, cámara y feel.

## 9. Implementado (2026-12-20)

Los 19 temas están jugables con su mapa, cámara, feel, viaje e historia. Todo se ajusta en `data/levels.json` (bloques `map`, `camera`, `feel`, `skin`, `viaje`, `story`, `params`; la `_nota` del archivo explica cada uno).

**Dónde vive cada cosa**: mapas en `level_builder.gd`, piel y cielo en `world_skin.gd` + `assets/shaders/trip_*`, cámara en `follow_camera.gd` (`PRESETS`), impactos en `feel.gd`, diálogos en `story_director.gd`, giros en `scripts/level/twists/`, autos en `scripts/vehicles/`. La energía por compás y los drops de cada tema salen de `tools/audio/analyze_songs.py` → `data/song_map.json`.

**Cambios respecto de este diseño**
- La cámara "clasica" quedó en 38°/11 m (la que ya estaba elegida), no en 55°/17 m. Los números de los presets de la sección 2 son los de `FollowCamera.PRESETS`; un test exige que todas muestren al menos 23 m adelante.
- Lowrider va por tramos: tres controles policiales que se abren con cogollos. Sin eso, las 10 cuadras se cruzaban en 25 s y el tema dura más.
- En los temas de jefe (7 y 17) la parada se abre cuando cae el jefe; los cogollos son la munición de humo.
- Los temas digitales del lado B usan la escena nueva `red`.
- Se agregó el esquive: un pasito en el beat pegado a un poli que te persigue lo hace trastabillar ("¡ZAFASTE!").
- Opción nueva "Reducir destellos".

**Revisar visualmente**: `godot --path . --resolution 1280x720 res://tools/tour.tscn -- <carpeta> [1,2,7 | todos] [frames corriendo] [fin]` saca capturas de cada tema; con `fin` salta al final.

**Falta**: jugarlo con manos humanas. La dificultad y los tiempos se probaron con bots y tests, no con jugadores. Los textos siguen siendo provisorios.
