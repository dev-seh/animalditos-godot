# El ritmo como núcleo de la persecución

Revisión del 2026-12-20. Se armó con los skills `godot-audio`, `audio-design` y `game-feel`.

## Diagnóstico: por qué se sentía como un agregado

- **La amenaza no iba al ritmo.** El poli "latía" con el beat, pero te agarraba en cualquier momento
  apenas te tocaba. Leer el tempo no te salvaba de nada. El esquive solo existía con un poli ya a 4 m o menos.
- **Los premios eran números.** El combo, el FLOW (+8 % de velocidad) y la bola a mitad de precio no cambiaban
  *cómo* escapabas. El único premio fuerte, el sprint sin cansarte, no se veía en pantalla.
- **Agarrar un cogollo en el beat dependía de la suerte**: de por dónde pasabas, no de cuándo apretabas.

## La regla nueva: el beat es el reloj de la persecución

Se sigue al género de acción rítmica que no castiga: todo el mundo va al beat, y apretar en tempo
amplifica lo que hacés. "Premia y no castiga" sigue valiendo: fuera de tempo se puede jugar y ganar.

### 1. El manotazo va en el beat (`scripts/cops/cop.gd`)
- Si un poli te persigue y en un beat te tiene a **5 m** (`LUNGE_RANGE`), **avisa**: "!!" en la cabeza,
  un cono que destella, el sonido `warn` y un **anillo rojo a tus pies** que se cierra justo en el beat siguiente.
  En el indicador de ritmo, ese beat llega en rojo.
- En ese beat **se tira**: recorre 3 m (`LUNGE_REACH`) durante la ventana "bien" del juez (130 ms, 195 ms con ayuda).
- Al cerrarse la ventana se resuelve el manotazo:
  - si hiciste un **pasito en ese beat**, le **zafás** aunque te tenga encima: trastabilla 1 o 2 beats y baja el bardo;
  - si no hiciste pasito y quedaste a **1.7 m** o menos, **te agarra**;
  - si no llegó, se queda medio beat.
- Entre beats, tenerlo encima **no** te agarra. Sin música (tests, bench) se usa el contacto de antes.
- Sin ritmo igual se puede zafar: sprintando, en el beat de aviso le sacás ~2 m, y el manotazo no te alcanza.

### 2. Marchas (`GameState.gear`)
- Cada pasito en el beat suma a la racha. Con rachas de **1, 3, 5 y 8** subís a las marchas **1, 2, 3 y 4**. La 4 es FLOW.
- Velocidad del sprint al ritmo según la marcha: ×1.0, 1.0, 1.05, 1.10 y **1.17**. El pasito también crece con la marcha.
- Fuera de tempo **bajás una marcha**, no a cero. Un compás sin pasitos también baja una.
- HUD: `MARCHA 2  ●●○○   x5`. Al subir de marcha suena un tono y la cámara da un golpe; bajar es silencioso.

### 3. Perderlos al ritmo (`GameState.step_heat`)
- Sin que te vean, el bardo empieza a bajar **0.6 s antes por marcha** y baja **una vez más rápido por marcha**:
  en FLOW, 5 veces más rápido que sin ritmo. Zafarle a un manotazo también lo baja (−0.35).

### 4. Imán en el beat (`Player._magnet`, `Cogollo.attract`)
- El pasito chupa los cogollos cercanos: **3.5 m** si fue "bien" y **5.5 m** si fue "justo". Cuentan con la nota de ese pasito.

## Qué no cambió
- El pasito va en la tecla de sprint. Mantener la tecla = sprint común (gasta aguante).
- FLOW sigue sumando brillo y graves a la mezcla. Nunca se apaga la música por no estar en FLOW.
- Los patrulleros te levantan por contacto: un auto no "se tira" al ritmo. Queda pendiente decidir si lo hace.

## Giros
- **Tema 1 (tutorial):** se agregó el paso "llegá a MARCHA 3". Cuando un poli avisa por primera vez,
  la tarea pasa a enseñar el manotazo hasta que le zafes.
- **Jefes:** el alcance del aviso y del manotazo crece con su tamaño. El radar se sigue esquivando con el pasito.
- El resto de los giros usa los mismos ganchos (`rhythm_hit`, `register_rhythm`, `in_rhythm`) y no cambia.

## Para ajustar jugando
- `LUNGE_RANGE`, `LUNGE_REACH` y `catch_distance` en `cop.gd`: dificultad del manotazo.
- `GEAR_STEPS`, `GEAR_DECAY` y `GEAR_DELAY` en `game_state.gd`, y `GEAR_SPEED` en `player.gd`.
- Con la marcha 4, Seh hace hasta 8 m por beat. Si la cámara se queda corta, subir `MIN_AHEAD` en `follow_camera.gd`.
