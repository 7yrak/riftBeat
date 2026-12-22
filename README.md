# RiftBeat

Juego arcade rítmico de dos dimensiones creado con Godot para Android.

El jugador debe sobrevivir durante 45 segundos, saltando obstáculos y cambiando
entre las dimensiones cyan y magenta al compás de 120 BPM.

## Estado

- Motor: Godot 4.7.1.
- Plataforma principal: Android en orientación horizontal.
- Versión: `0.3.0` (renovación visual; ver [`CHANGELOG.md`](CHANGELOG.md)).
- Renderizador: GL Compatibility.
- APK más reciente: `release/RiftBeat-latest.apk`.
- Pruebas automatizadas: `tests/smoke_test.gd`.

El estado vigente y el siguiente paso exacto se mantienen en
[`docs/ESTADO_ACTUAL.md`](docs/ESTADO_ACTUAL.md).

## Continuidad

Antes de modificar el proyecto:

1. Leer este archivo.
2. Leer completamente `docs/ESTADO_ACTUAL.md`.
3. Revisar las últimas entradas de `docs/BITACORA.md`.
4. Leer las decisiones vigentes de `docs/DECISIONES.md`.
5. Ejecutar `git status`, comprobar la rama y revisar el historial reciente.

La bitácora es acumulativa: las entradas anteriores no se borran ni se
reescriben.

## Controles

- Mitad izquierda de la pantalla: cambiar de dimensión.
- Botón central: usar **Rift Pulse** sobre un bloque agrietado cercano.
- Mitad derecha de la pantalla: saltar con el **Rift Roll**, un giro de cinco
  cuartos con dirección vinculada a la dimensión, estela y golpe de aterrizaje.
- Teclado para desarrollo: `Tab` cambia, `E` o `X` usa Rift Pulse, `Espacio`
  salta, `P` pausa y `R` reinicia.

En Android el juego se bloquea en horizontal automática: funciona en las dos
posiciones apaisadas del teléfono.

## Sistema modular de obstáculos

El catálogo registra 12 piezas básicas. Cada instancia combina seis grupos de
propiedades: dimensión, movimiento, gravedad, destrucción, ritmo y reacción.
La primera integración jugable incluye:

- prensa rítmica que se extiende y retrae por compases;
- zona de gravedad ligera que alarga el salto;
- bloque agrietado destructible con Rift Pulse.

Las otras nueve piezas están catalogadas para futuras combinaciones, pero no se
introducirán en etapas hasta validar estos tres prototipos.

El contrato, catálogo y reglas de introducción se mantienen en
[`docs/OBSTACULOS.md`](docs/OBSTACULOS.md).

## Estilo visual

Desde `0.3.0` todo el arte sigue siendo procedural, sin texturas ni recursos de
terceros, con estética neón retro en cyan, magenta y dorado:

- `scripts/visual/rift_backdrop.gd`: cielo, estrellas con paralaje, portal que
  late con el pulso, ciudad, piso en perspectiva y ecualizador.
- `scripts/visual/rift_fx.gd`: partículas, anillos, textos flotantes, destello y
  sacudida de cámara (máximo 220 partículas).
- `scripts/game.gd`: pistas con marcas de ritmo, obstáculos, cubo, HUD, botones
  y pantallas. La sección visual solo dibuja; no toca puntaje ni colisiones.

Capturas de referencia en [`docs/capturas/`](docs/capturas/). Para regenerarlas
hace falta un entorno con GPU o Xvfb (no sirve `--headless`):

```powershell
godot --path . --script res://tests/capture_preview.gd
```

Las imágenes quedan en `.godot/riftbeat-*.png`.

## Ejecutar las pruebas

```powershell
godot_console --headless --path . --script res://tests/smoke_test.gd
godot_console --headless --path . --script res://tests/obstacle_system_test.gd
```

## Generar el APK

Con Godot 4.7.1, sus plantillas de exportación y el SDK Android configurados:

```powershell
powershell -ExecutionPolicy Bypass -File tools/export_android.ps1
```

El script ejecuta las pruebas antes de exportar y actualiza el checksum
`release/RiftBeat-latest.apk.sha256`.

## Estructura

```text
docs/
├── BITACORA.md
├── DECISIONES.md
├── ESTADO_ACTUAL.md
├── OBSTACULOS.md
└── capturas/
assets/
release/
scenes/
scripts/
tests/
tools/
```

La implementación visual y el sonido del pulso se generan proceduralmente; no
hay recursos audiovisuales de terceros. La tipografía es la fuente por defecto
de Godot.

## Repositorio

- Remoto oficial: `https://github.com/7yrak/RiftBeat.git`
- Rama principal: `main`
- Licencia: pendiente de definición.

## Publicar en Ludoteca

Cada versión de este juego queda descargable en Ludoteca, el catálogo privado de APK (regla de Sergio para todos los juegos, también para las tareas que se le pasen a Codex). Se publica sola desde `main`:

1. Sube `version/code` y `version/name` en el preset Android de `export_presets.cfg` y `config/version` en `project.godot`, con el mismo nombre de versión. Un código que ya está publicado no reemplaza la descarga vigente.
2. Deja el cambio en un PR hacia `main`. El merge lo hace Sergio.
3. El job de Jenkins `ludoteca-riftbeat` (repositorio `7yrak/ludoteca`) revisa `main` de este repositorio cada 10 minutos. Si cambió, corre `tests/obstacle_system_test.gd` y `tests/smoke_test.gd`, exporta la APK con Godot 4.7.1, comprueba paquete, arquitectura y firma, y la publica. No hay que lanzar nada a mano.
4. Comprueba en Ludoteca la versión, el código y el SHA-256.

La APK de `release/` y `tools/export_android.ps1` son el flujo manual anterior. Lo que se descarga es la compilación de Ludoteca, así que no hace falta versionar una APK nueva en el repositorio.
