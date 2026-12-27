# Estilo visual: pintado a mano

Elegido por el dueño: el estilo 5 de `docs/estilos/` sin cambios, más un contorno fino **solo en los personajes**.
Referencia: `docs/estilos/estilo_5.png`. Código: `client/art/`. Muestra viva: `res://tools/styles/style_viewer.tscn`.

La idea en una frase: formas redondeadas, color vivo, pinceladas visibles, **luz cálida y sombra fría**.

## Paleta por rol

Todo color sale de `ArtKit.PALETTE`. No se escriben colores sueltos en otros archivos; si falta un rol, se añade ahí.

| Personajes | Hex | Mundo | Hex | Mundo | Hex |
|---|---|---|---|---|---|
| `skin` piel | `#e8a77a` | `grass` hierba | `#5ca82f` | `wood` madera | `#6f4227` |
| `skin_shadow` | `#b96e53` | `grass_light` | `#8eca37` | `wall` muro | `#e6d2a6` |
| `lip` labio | `#b35951` | `dirt` tierra | `#c4995b` | `roof` tejado | `#b4462b` |
| `hair` pelo | `#6b391d` | `tuft` matas | `#72bd30` | `water` agua | `#37d3ce` |
| `hair_blonde` | `#dbad52` | `rock`, `stone` | `#8a919c` | `water_deep` | `#10709e` |
| `iris` | `#2c78a9` | `moss` musgo | `#7eae26` | `foam` espuma | `#e4fbf7` |
| `cloth` tela | `#2e4378` | `foliage` | `#3c8a37` | `glow` ventanas | `#ffc65b` |
| `underwear` | `#8c485d` | `leaves` hojas | `#5bae39` | `flower_red` | `#e83f3a` |
| `leather` cuero | `#7a4829` | `foliage_red` | `#b32925` | `flower_white` | `#f4f1e6` |
| `metal` | `#a9b5c8` | `leaves_red` | `#e24535` | `flower_yellow` | `#f7c429` |
| `metal_dark` | `#5c6780` | `fx` efecto | `#ffaf35` | `sky` cielo | `#8ec7e8` |
| `accent` rojo | `#c22b26` | `fx_core` | `#fff6d7` | contorno | `#2e141c` |
| `gold` oro | `#e8b136` | `pupil` | `#17121a` | `eye_white` | `#f1ece2` |
| `blood` sangre | `#a3161c` | `holy` celeste | `#a9dcff` | | |
| `blood_dark` | `#4e0a14` | `holy_deep` | `#4b86c9` | | |

## Formas

- Proporciones **Realista** (las del maniquí actual). Nada de chibi.
- Redondeado: nada de facetas ni aristas vivas en piezas orgánicas. Las aristas vivas solo en espada, tablas,
  tejas y marcos (por encima de 60°). En personajes el redondeado se hornea (`client/art/bake.gd`).
- Detalle legible a tamaño de juego (un personaje mide unos 100 px): nada menor de 3 cm (2 px). Un detalle
  que importe debe tener 6 cm o más y un color distinto del fondo de la pieza.
- Silueta primero: cada objeto se reconoce por su contorno, sin depender de la textura.
- Presupuesto de triángulos (malla de origen, antes de redondear): pieza de armadura 600; peinado o barba 400;
  arma 300; accesorio pequeño 200; roca o mata 300; árbol 2 000; casa 3 000. Personaje completo en pantalla: ≤ 25 000.
- Comparte mallas y materiales; lo repetido (hierba, flores, piedras) va en una sola malla o en `MultiMesh`.

## Cómo se pinta (sin texturas a mano)

```gdscript
var sun := ArtKit.environment(1.0)              # luz, cielo, brillo y acabado; sun.set_day(0..1)
add_child(sun)
mesh.material_override = ArtKit.material("wood")                 # escenario y objetos, sin contorno
mesh.material_override = ArtKit.material("cloth", Color(1, 0.8, 0.8))  # con matiz
ground.material_override = ArtKit.material("grass_flat")         # "grass" usa COLOR.r camino, COLOR.g orilla
river.material_override = ArtKit.material("water")               # COLOR.r: 0 centro, 1 orilla
crate.material_override = ArtKit.material("wood", Color.WHITE, true)   # algo que se mueve
ArtKit.apply_character(character)                                # héroe, habitantes y enemigos
ArtKit.snap_camera(camera, 720.0)                                # cada vez que se mueva la cámara
```

- Las pinceladas, el degradado (más oscuro cerca del suelo), la luz desde arriba y la luz de borde cálida los
  pone el shader según el rol. No se pintan degradados a mano ni se añaden texturas con sombras dibujadas.
- Las mallas de Blender usan los nombres de material de siempre (`piel`, `pelo`, `tela`, `cuero`, `acero`,
  `acero_osc`, `oro`, `rojo`…); `ArtKit.ROLES` los traduce. Un material nuevo necesita su entrada ahí.
- Tras cambiar o añadir un modelo de personaje o arma:
  `godot --headless --path . -s res://client/art/bake.gd`. Si falta, el juego avisa y lo calcula en marcha (lento).
  Una pieza nueva (otro set, otra arma) hay que añadirla también a `bake.gd`.
- `apply_character` se llama una vez; sigue solo a `equip()`, `refresh()`, `dye()`, `flash()` y `arm()`.
- El cuerpo se dibuja como **una sola malla** (más contorno): las piezas originales quedan con `layers = 0` y conservan sus materiales. Se rehace sola al cambiar de pieza o color y se comparte entre personajes iguales.
- Pintura de cerca (`ArtKit.CHARACTER_PARAMS` y `paint.gdshader`):
  - **Piel y cara**: casi todo degradado, pincelada grande y muy suave; cálida arriba, más fría por debajo. Nada de vetas.
  - **Metal**: degradado limpio de arriba abajo, un brillo contenido; la sombra es gris azulado de acero, no azul vivo.
  - **Pelo, tela y cuero**: pincelada visible.
  - La sombra propia solo oscurece con suavidad (`shadow_floor`); la del escenario sigue cayendo sobre el personaje.

## Luz

- Un sol: desde la izquierda y algo de frente, alto; sombras suaves. Lo cálido es lo iluminado y lo frío la sombra
  (nunca sombra negra ni gris). No hay luz ambiente: la sombra la tiñe el material.
- Luces puntuales solo cálidas y pocas (ventanas, hogueras, forja), alcance 2-3 m, sin sombra.
- Brillo (glow) suave, solo para lo que emite: ventanas, fuego, filos y magia.
- **Noche**: `set_day(0)` enfría y baja el sol, oscurece el cielo y cierra algo la viñeta. Los colores de la paleta
  no cambian. De noche, lo interactivo se apoya en luces cálidas y efectos para que se lea.

## Escenarios

Método tomado de la referencia que admira el dueño (ver `DISENO.md`); los diseños son siempre propios.

- **Suelo tranquilo donde se pelea:** centro despejado, poco contraste, sin flores ni piedras sueltas
  (`grass_flat`, camino liso). El detalle va en los bordes y enmarca la pantalla: árboles, rocas, flores, agua.
- **Luz con manchas:** `ArtKit.set_dapple(0.55)` añade sombra de hojas y claros de sol al escenario (no a los
  personajes). Es opcional y por mapa; apagada es el aspecto de referencia. No usarla si tapa los avisos.
- **Agua clara:** se ve el fondo por color (centro hondo, orilla clara), espuma en los bordes; hojas flotando
  como piezas sueltas de `leaves`.
- **Una paleta por mapa:** playa, río, aldea o nieve se distinguen de un vistazo (se cambia el matiz del suelo y
  la vegetación con `tint`, no los colores de los personajes).
- **El golpe deja huella:** grietas, polvo, sangre; el enemigo envuelto en su elemento (`aura` con su rampa).
- **Los efectos nunca tapan a los personajes:** cortos, a los lados o en el suelo; un color por evolución.

### Cómo se construye un escenario (la ciudad es el ejemplo)

- `client/world/world_kit.gd`: cajas, troncos, bolas y láminas con su color en cada vértice; todo comparte `ArtKit.scenery_material()`.
- Lo fijo se funde por bloques de 16 m; lo repetido (árboles, matas, arbustos) va en `MultiMesh`; cada edificio es una sola malla para poder transparentarlo.
- Lo que tape al héroe abre una ventana punteada (`reveal`); los edificios se vuelven translúcidos.
- Cada taller lleva un emblema grande sobre el tejado y sus enseres delante, dentro de su propia colisión.
- De noche se encienden ventanas, faroles y braseros (`set_day`).
- El rincón de referencia es el estanque del árbol rojo (casilla 30, 37).
- Bordes: bosque alto al norte y al oeste; al sur y al este, bajo delante, para no tapar al héroe.

## Contorno

- Solo personajes: cuerpo, cara, pelo, barba, armadura y **arma en la mano**; héroe, habitantes y enemigos.
- **Nunca** en escenario, objetos, armas tiradas, agua ni efectos.
- 1,5 px a 720p (crece en proporción con la resolución), color `#2e141c`, no negro. Sin líneas en ojos, cejas ni boca.
- Lo pone `apply_character`; no se crean contornos a mano.

## Efectos

Formas pintadas a brocha: tres tonos planos (núcleo, medio, filo oscuro), bordes rotos por las pinceladas,
sin neón ni degradados suaves, sin contorno de personaje. Son opacos para leerse sobre hierba, camino y agua.
Todo sale de `client/art/fx/art_fx.gd` (lámina: `tools/styles/fx_sheet.tscn`).

```gdscript
var fx := ArtFx.new(); add_child(fx)          # una vez por escena de combate
fx.sword_trail(hero, "steel", 0.3)            # estela del arma en mano durante el golpe
fx.slash(hero.position + Vector3.UP, dir, 1.8, 130.0, "steel", step == 1)   # 360 = torbellino
fx.thrust(hero.position + Vector3.UP, dir, 3.0, "knight")                   # estocada
fx.impact(punto, "gold", 1.6)                 # estrella y esquirlas (1 = normal, 1.6 = crítico)
fx.dust(pies, 1.2);  fx.cracks(suelo, 1.5);  fx.shockwave(suelo, 2.5, "muro")
var aura := fx.aura(hero, "berserker", 6.0)   # sigue al personaje; fx.stop(aura)
fx.blood(punto, "blood", 1.0, altura_del_suelo)
fx.block(pos, hacia_el_atacante, "muro");  fx.parry(pos, hacia_el_atacante)
var open := fx.vulnerable(enemigo, 2.0)       # "enemigo abierto"; quitar con fx.stop(open)
fx.telegraph_circle(c, 2.0, 0.8);  fx.telegraph_cone(a, dir, 3.0, 90.0, 0.6);  fx.telegraph_line(a, dir, 4.0, 1.0, 0.5)
```

`dir` va en el plano del suelo; radios y alcances en metros (40 px de simulación = 1 m). La rampa es un nombre o
`[núcleo, medio, borde]`:

| Rampa | Uso |
|---|---|
| `steel` | golpe normal del guerrero |
| `berserker` | Berserker: rojo sangre |
| `muro` | Muro: oro y acero |
| `knight` | Caballero: celeste y blanco |
| `gold`, `fire` | remate, crítico, parry, mejora |
| `hurt`, `blood` | daño recibido, sangrado |
| `danger` | avisos de ataque enemigo (siempre esta, para aprender a leerla) |
| `dust`, `ground` | polvo y grietas |

- Un golpe normal lleva estela + impacto; el fuerte añade polvo o grietas; el remate, onda.
- Duran poco (≤ 0,5 s) salvo marcas (grietas, sangre), auras y avisos. No tapan la cara ni el aviso enemigo.
- Los efectos se reciclan (una malla, un material): no se crean materiales ni mallas por golpe.

## Poses fuertes y acentos

Lo pintado no perdona una animación blanda a 100 px de alto:

- **Anticipación, contacto, seguimiento**: preparar en la dirección contraria (arma bien atrás, cuerpo encogido),
  llegar al contacto en 2-3 fotogramas y quedarse 60-120 ms en una pose extrema, con el peso en la pierna de delante.
- La silueta del contacto se lee sola desde la cámara del juego: arma y brazos separados del tronco, piernas abiertas.
- Cada habilidad, una silueta distinta (vertical para pisotón, horizontal larga para estocada, giro para torbellino).
- **Acento de barrido (smear)**: entre anticipación y contacto, la estela (`sword_trail`) hace de barrido; en
  golpes muy rápidos, además un `slash` o `thrust` durante 1-2 fotogramas. Se puede estirar el arma hasta 1,3×
  en el fotograma más rápido; nunca deformar la cara ni el tronco.
- Al contacto: congelado corto (`hitstop` 35-70 ms), destello y retroceso del golpeado en la dirección del golpe.
- Enemigo abierto: pose desequilibrada **y** marca `vulnerable`; las dos, para que se vea de lejos.

## Interfaz

- Interfaz: paneles oscuros morados (`#17151e`), texto hueso (`#f2ede4`), texto secundario `#a9a3b3`,
  acento dorado (`#ffc85e`). Vida roja `accent`, recurso dorado, información azul `iris`. Sin degradados chillones.
  La interfaz va por encima del acabado de color (capa 0 o superior).

## Sí y no

| Sí | No |
|---|---|
| Colores de la paleta, saturados y cálidos | Grises neutros, negro puro, blanco puro en grandes áreas |
| Formas redondas y gruesas | Agujas, rejillas, detalles de 1 px, chibi |
| `ArtKit.material` por rol | `StandardMaterial3D` nuevos, texturas fotográficas, PBR |
| Contorno en personajes | Contorno en árboles, casas, cofres o efectos |
| Malla compartida y horneada | Subdividir o suavizar en cada personaje en marcha |
| Diseños y nombres propios | Copiar el video o Overgeared |

## Lista para aceptar un elemento nuevo

1. ¿Usa solo roles de la paleta y materiales de `ArtKit`?
2. ¿Se reconoce a tamaño de juego, con la cámara real (pitch −35,264°, yaw 45°, size 9,75)?
3. ¿Sin facetas visibles y dentro del presupuesto de triángulos?
4. Personaje o arma en mano: ¿tiene contorno limpio en varias animaciones, sin líneas en la cara? ¿Horneado?
5. Escenario u objeto: ¿**sin** contorno?
6. ¿Se lee de día y de noche, sobre hierba y sobre tierra?
7. ¿Las pinceladas se quedan pegadas al moverse (personajes por `apply_character`; objetos móviles con `moving`)?
8. Captura junto a `docs/estilos/estilo_5.png`: ¿parece del mismo juego?

## Rendimiento (reglas)

- Calidad en `client/art/quality.gd`: `baja`, `media` (por defecto) y `alta`, guardada en
  `user://settings.cfg`; tope de 60 FPS. `media` dibuja el 3D a 864 líneas como mucho.
- No crear sombreadores ni materiales con variantes nuevas a mitad de partida (una congeló 0,8 s).
- Todo lo que se vea en la ciudad se construye al cargar, detrás de la pantalla de carga.
- Habitantes y figuras secundarias: `ArtKit.apply_character(figura, false)` (sin subdividir).
- Árboles: completos dentro de la ciudad, `forest*` en el borde; la sombra la da la copa `shade`.
- Ruido y empedrado van horneados (`bake.gd`), no calculados por píxel.
- Plaza: menos de 350 000 triángulos contando sombras.
