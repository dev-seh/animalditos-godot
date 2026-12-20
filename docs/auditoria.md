# Auditoría técnica de Animalditos (2026-12-20)

Hecha con los skills de gamedev: performance-optimization, godot-gdscript, godot-3d-essentials,
camera-systems, game-ui-ux, input-systems, audio-design y godot-gdscript-headless-testing.

**Cómo se midió.** `tools/bench.tscn` arma el peor caso que se puede repetir: tema 16 (mapa de 6×6), bardo máximo,
13 polis, 2 patrulleros y el jugador corriendo y tirando humo. Mide el tiempo de cada frame
sin VSync, a 1080p. La PC de prueba tiene un Ryzen 3 2200G, una RX 480 de 4 GB y 16 GB de RAM.
Se usó el binario del editor de Godot 4.7.2, que es más lento que un build exportado.

```
godot --path . --resolution 1920x1080 res://tools/bench.tscn -- salida.json 16 15 smoke alto
godot --headless --path . res://tools/bench.tscn -- salida.json 16 15        # sólo CPU
```

## Resultado (tema 16, 1080p)

| | promedio | p99 | peor frame | GPU |
|---|---|---|---|---|
| Antes (Forward+) | 8.6 ms | 70 ms | 1092 ms | 3.0 ms |
| Después, Alto (Mobile) | 5.0 ms | 8.3 ms | 29 ms | 1.9 ms |
| Después, Bajo (Mobile) | 3.8 ms | 7.3 ms | 20 ms | 0.8 ms |

El promedio ya andaba bien. El problema eran los **tirones**: frames de 70 ms a 1 s en los
momentos clave, como el primer cogollo y la aparición de polis y patrulleros.

## Lo que se encontró y se arregló (por impacto)

1. **El primer cogollo trababa el juego unos 60 ms.** Cada cogollo creaba materiales nuevos y
   Godot recompilaba su shader cada vez que no quedaba ninguno vivo. Ahora los materiales son
   compartidos (`Cogollo._shared`, `SmokeBall.ball_material`) y se precalientan durante la intro
   (`game.gd::_prewarm`), junto con los modelos del poli, del patrullero y el humo.
2. **Renderer: de Forward+ a Mobile.** Las capturas se ven iguales, pero Mobile usa la mitad de
   GPU y no tiene los tirones de Forward+ en esta PC. Además es el mismo renderer que sirve para
   Steam Deck, Android y Mac. Para volver atrás: `rendering/renderer/rendering_method` en
   project.godot.
3. **Los polis aparecían todos juntos.** Cada uno cuesta entre 10 y 20 ms de CPU al
   instanciarse, y al subir el bardo salían 6 en el mismo frame. Ahora salen de a uno, cada
   0.12 s (`CopSpawner.SPAWN_STAGGER`), y el patrullero sale en un tick sin poli nuevo.
4. **Interpolación de física activada.** El jugador y la cámara se movían a 60 Hz, así que en
   monitores de 120 o 144 Hz el movimiento temblaba. El esqueleto del jugador ahora se anima en
   el tick de física para que el arma siga a la mano.
5. **CPU de los polis.** Las poses de reposo de los huesos se calculaban en cada frame; ahora
   se guardan una vez. "¿Está en el humo?" se calcula una vez por tick y no una vez por poli.
6. **Cámara.** El look-ahead pegaba un latigazo al dar vuelta; ahora se suaviza solo
   (`look_ahead_smoothing`).
7. **Opciones nuevas.** Hay un preset de calidad (Alto, Medio, Bajo) y un interruptor de
   VSync, y los dos se guardan en el progreso.
   - Alto: MSAA 2× y sombras de 4096.
   - Medio: FXAA y sombras de 2048.
   - Bajo: render al 75% con FSR, sin sombra del sol y con los faroles sin luz real.
8. **Herramientas.** `tools/ui_shot.gd` emitía `collected` con un argumento menos; ya está
   corregido. El bench acepta un presupuesto en ms y sale con código 1 si se pasa, así que sirve
   para CI.

## Revisado y sin cambios (está bien)

- **Guardado.** La escritura es atómica, con .bak y versión; si el progreso es de una versión
  más nueva, no se pisa.
- **Input.** Usa teclas físicas, así que anda en AZERTY. La zona muerta es de 0.2 y
  `get_vector` es radial. Se pausa al perder el foco.
- **Audio.** Hay buses Music y SFX con limitador en Master y curva cuadrática en los sliders.
- **Tests.** Son 137, y `run_tests.gd` ya sale con código 1 si alguno falla.
- **Draw calls y polígonos.** Son entre 270 y 450 draw calls y unos 130k triángulos, sin
  necesidad de MultiMesh por ahora.
- **Navmesh.** Una consulta de camino que cruza todo el mapa tarda menos de 1 ms.

## Pendiente o para decidir

- Al salir, Godot avisa "2 resources still in use at exit". Ya pasaba antes y es inofensivo.
- Las reglas de cámara de `docs/niveles.md` (deadzone, 23 m de vista, presets) siguen sin
  aplicar porque esperan tu aprobación.
- No hay controles táctiles: sin joystick no se puede jugar en el celular.
- El primer patrullero a veces cuesta unos 30 ms, por el instanciado del FBX en la CPU.
- No hay plantillas de exportación instaladas. Hace falta medir en un build release.

## ¿En qué dispositivos corre bien?

En esta PC el juego usa menos de 2 ms de GPU y entre 0.5 y 3.5 ms de CPU por frame, contra
un presupuesto de 16.7 ms para 60 FPS. Todo lo que sigue, salvo esta PC, son
**estimaciones**: se escaló el tiempo de GPU medido por la potencia relativa de cada equipo.

- **Medido:** Ryzen 3 2200G + RX 480. Más de 200 FPS en Alto a 1080p.
- **PC con gráfica dedicada de 2014 o más nueva** (GTX 750 Ti, RX 460 o mejor): 60 FPS en
  Alto a 1080p.
- **Gráficos integrados modernos** (Vega 8, Iris Xe, Radeon 680M): 60 FPS en Alto o Medio.
- **Notebooks viejas con Intel UHD 620 o HD 520**: unos 30 FPS en Alto y unos 60 en Bajo.
  Por debajo de eso (Intel HD 4000) no se recomienda.
- **Steam Deck:** debería ir a 60 FPS en Alto a 1280×800. El joystick ya está soportado. Falta
  exportar para Linux y probarlo.
- **Mac con Apple Silicon:** el renderer Mobile anda sobre Metal, así que debería ir bien. No
  se probó.
- **Android o iPhone:** el rendimiento alcanzaría en un gama media de 2020 en adelante, en
  Bajo. Pero hoy no se puede jugar: faltan controles táctiles y adaptar la UI.
- **Web:** no se recomienda todavía. El renderer Compatibility tiene tirones de 60 a 130 ms
  porque compila shaders en el momento. Además el audio del navegador tiene latencia, que
  afecta al ritmo, y la descarga pesa unos 190 MB.

**Requisitos sugeridos.**
- Mínimo: CPU de 4 núcleos (2015 o más nueva), 4 GB de RAM, GPU con Vulkan y 1 GB de VRAM, en
  calidad Bajo.
- Recomendado: 8 GB de RAM y una gráfica dedicada o integrada moderna, en calidad Alto.
- El juego usa unos 100 MB de RAM y entre 180 y 280 MB de VRAM.
