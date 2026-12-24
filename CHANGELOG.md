# Changelog de RiftBeat

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/).
Las versiones siguen `version/name` del preset Android.

## [0.3.2] - 2026-12-24

### Corregido

- Si entra una llamada o se cambia de app en plena partida, al volver está en
  pausa en vez de seguir corriendo.

## [0.3.1] - 2026-12-24

### Corregido

- El botón Atrás de Android ya no cierra el juego en plena partida: pausa,
  desde la pausa o el resultado vuelve a la portada y desde la portada sale.

## [0.3.0] - 2026-12-22

Renovación visual completa. La jugabilidad, el puntaje, las colisiones y los
controles no cambian.

### Agregado

- Fondo procedural en capas: cielo en degradado, nebulosas, estrellas con
  paralaje, portal en franjas que late con el pulso, dos capas de ciudad con
  ventanas y antenas, piso en perspectiva que avanza con el mundo, líneas de
  velocidad y ecualizador animado.
- Marcas de ritmo sobre cada pista: cada marca llega bajo el cubo justo en un
  pulso de 120 BPM, con marcas reforzadas en el primer tiempo de cada compás.
- Sistema de efectos (`scripts/visual/rift_fx.gd`) con partículas, anillos,
  textos flotantes, destello de pantalla y sacudida de cámara, con límite de
  220 partículas.
- Feedback de acciones: chispas al correr, polvo al saltar, chispas al
  aterrizar, rayo y estallido al cambiar de dimensión, fragmentos y
  "QUIEBRE +N" al romper un bloque, "+N" por obstáculo superado, aviso de
  combo cada 5, golpe con sacudida, tinte rojo y "-1 VIDA".
- Silueta punteada del cubo en la otra dimensión y plataforma de impacto que
  late bajo el jugador.
- Retícula giratoria sobre el bloque agrietado cuando el Rift Pulse lo alcanza.
- Fuegos artificiales en la pantalla de victoria.
- Capturas antes y después en `docs/capturas/`.

### Cambiado

- Obstáculos con halo de neón, degradado, reflejo sobre la pista, chevrones en
  el bloque base, franjas de advertencia y luces en la prensa, y grieta
  luminosa en el bloque destructible.
- Zona de gravedad con borde ondulante, partículas ascendentes y porcentaje
  leído del catálogo.
- Cubo con sombreado, bisel, núcleo brillante y rebote con el pulso; su color
  cambia con transición al pasar de dimensión.
- HUD en paneles redondeados: puntaje que sube con animación, combo que se
  agranda al sumar, vidas como diamantes, barra de progreso con marcas por
  compás e indicador de gravedad en forma de etiqueta. El panel se vuelve
  translúcido si el cubo pasa por detrás.
- Botones táctiles redondeados con íconos, brillo al pulsarlos y cargas del
  Rift Pulse como diamantes; el botón vibra en rojo si no hay objetivo.
- Portada con logotipo con separación cromática, tarjetas de controles y
  llamado que late con el ritmo. Pantallas de fin y pausa en paneles con
  estadísticas.
- `tests/capture_preview.gd` genera además capturas de golpe y victoria.
- `tests/smoke_test.gd` verifica los efectos de cambio, golpe, quiebre y el
  límite de partículas.

## [0.2.0] - 2026-07-27

- Catálogo modular de 12 piezas y prototipos de prensa rítmica, gravedad ligera
  y bloque agrietado con Rift Pulse.

## [0.1.1] - 2026-07-27

- Rift Roll: salto con giro de cinco cuartos, estela y onda de aterrizaje.

## [0.1.0] - 2026-07-27

- Primer MVP Android: dos dimensiones, salto y supervivencia de 45 segundos.
