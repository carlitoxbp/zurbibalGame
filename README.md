# Zurbibal

Prototipo sandbox/supervivencia low-poly en **Godot 4.3+ (Forward+)** con terreno procedural, crafteo, construcción, NPCs, combate, pesca, domesticación y base multijugador ENet.

> Proyecto en desarrollo (prototipo). Comentarios y UI principalmente en español.

## Requisitos

- **Godot 4.3+** (probado con Godot 4.6.3, Forward+).
- Windows (el proyecto se ha probado en Windows).

## Ejecutar el proyecto

1. Abrir Godot 4.
2. Importar/abrir la carpeta del proyecto: `D:\proyectos\zurbibal` (o la ruta donde esté clonado).
3. Ejecutar la escena principal (`F5`).

Escena principal: `scenes/Main.tscn`  
Menú inicial: `scenes/StartMenu.tscn`

## Controles

| Acción | Tecla / Input |
|---|---|
| Moverse | `W A S D` |
| Saltar | `Space` (salto infinito activado para pruebas) |
| Correr | `Shift` |
| Mirar cámara | Mouse |
| Atacar / minar / talar | Clic izquierdo |
| Usar / colocar / comer / interactuar | Clic derecho |
| Interactuar con NPC (crafteo por especialidad) | Acercarse al NPC + clic derecho |
| Montar bote (cerca del bote) | `E` |
| Bajar del bote | `E` |
| Cerrar panel de crafteo | `E` |
| Inventario | `B` |
| Construcción (modo construir) | `G` |
| Linterna | `F` |
| Cambiar cámara 1ra/3ra persona | `F5` (bloqueado en 3ra persona si tienes arco equipado) |
| Debug colisiones | `F4` |
| Hotbar slots | `1-9` |
| Selección hotbar | Rueda del mouse |
| Consola/comandos | `Enter` |

## Sistemas incluidos

### Mundo procedural
- Terreno low-poly por chunks (no voxel por bloques visibles).
- Biomas: `pradera`, `bosque`, `playa`, `montaña`, `océano`.
- Semilla configurable/compartida.
- Carga/descarga de chunks por distancia.
- Generación con soporte de hilo (threaded) y colisiones.
- Agua/mar visual para chunks de océano.

### Supervivencia
- Stats: vida, hambre, stamina.
- HUD con barras y hotbar.
- Consumo de comida (clic derecho sobre item consumible).
- Guardado/carga en `user://savegame.json`.

### Inventario y hotbar
- Hotbar de 9 slots.
- Inventario tipo mochila (grid 9x3 / 27 slots).
- Límite de stack: **99**.
- Arrastrar y soltar items entre inventario y hotbar.
- El inventario empieza vacío (los items se obtienen al recogerlos/craftearlos).

### Crafteo y NPCs
- Crafteo por recetas (`ItemDatabase` + `CraftingSystem`).
- El crafteo general por tecla `E` fue desactivado: ahora se craftea con NPCs.
- Acércate a un NPC y haz **clic derecho** para abrir su crafteo.

NPCs incluidos (spawn cerca del jugador):
- **Herrero** (`Worker`): herramientas/armas de metal (`pico_piedra`, `pico_hierro`, `hacha_piedra`, `espada`, `espada_grande`, `daga`, `lanza`).
- **Carpintero** (`Medieval/Hooded Adventurer`): madera/construcción (`tablas`, `palo`, `pico_madera`, `hacha_madera`, `bloque_tabla`, `bloque_madera`, `bote`, `arco`, `flecha`).
- **Granjero** (`Farmer`): utilidad/supervivencia (`cuerda`, `cana_pescar`, `cebo`, `antorcha`, `bloque_piedra_labrada`, `bloque_arena`).

### Construcción
- Modo construcción con `G`.
- Ghost preview + validación de colocación.
- Colocación por bloque con raycast.
- Romper bloques colocados devuelve el item (requiere herramienta adecuada).
- Bloques colocables incluyen: tabla, madera, piedra labrada, arena.

### Combate y armas
- Daño cuerpo a cuerpo con manos/herramientas/armas.
- Armas: espada, espada grande, daga, lanza, arco.
- Hachas/picos hacen daño a mobs y sirven para recolectar/destruir recursos.
- Arco:
  - Requiere `flecha` en inventario.
  - Mantener **clic derecho** para cargar.
  - Soltar para disparar (más carga = más distancia/daño).
  - Solo en 1ra persona.
  - Las flechas se clavan en superficies y se pueden recoger.
- Feedback visual: mobs parpadean en rojo al recibir daño.

### Enemigos y boss
- Enemigos: slime, zombie, skeleton.
- Boss: **Rey Slime**.
- Boss dragón (`dragon_boss`) con vuelo/descanso/ataque/fuego.
- El zombi usa animación de crawl y ajuste in-place para evitar desplazamiento por root motion.
- Loot de bosses:
  - Rey Slime: recursos aleatorios.
  - Dragón: diamantes, oro y `carne_dragon` (cura vida y hambre al máximo) + extra.

### Animales y domesticación
- Animales terrestres y acuáticos.
- Animales acuáticos (océano): tiburón, delfín, peces, mantarraya, ballena.
- Tiburón agresivo en agua; animales acuáticos no se mueven en tierra y reciben daño fuera del agua.
- Lobo: puede salir dócil o agresivo (aleatorio).
- Caballo: dócil/domesticable, pero puede dar patada si te acercas sin zanahoria.
- Mascotas guardadas en `user://savegame.json`.

### Pesca y bote
- Caña de pescar (`cana_pescar`) y minijuego de pesca.
- Cebo (`cebo`) crafteable (carne + cuerda), se consume al lanzar y atrae peces.
- Bote (`bote`) crafteable y colocable en agua; se monta con `E`.

### Comandos de consola
Abrir consola con `Enter`.

- `/help`
- `/give <item_id> [cantidad]`
- `/spawn <tipo>`
- `/heal`

Ejemplos:
- `/give arco 1`
- `/give flecha 20`
- `/spawn dragon_boss`

## Estructura del proyecto

```text
autoload/      # Singletons (ej. NetworkManager)
assets/        # Modelos, iconos, paquetes importados
scenes/        # Escenas Godot (.tscn)
scripts/       # Lógica GDScript
docs/          # Documentación adicional
```

## Multijugador (base)

- ENet básico con lobby/host/join.
- Semilla compartida del mundo.
- Replicación básica de jugadores (posición/rotación/nombre).
- Estado actual: prototipo funcional base (no hay autoridad de servidor completa para combate/inventario/bloques).

## Notas de desarrollo

- El proyecto incluye assets de terceros importados en `assets/` (KayKit, Quaternius, etc.). Revisa sus licencias antes de redistribuir.
- Hay lógica de prueba para facilitar desarrollo (por ejemplo salto infinito y kit de prueba en algunas versiones/scripts).
- Guardado local: `user://savegame.json`.

## Documentación adicional

- `docs/CONTROLES_Y_SISTEMAS.md`
- `docs/DESARROLLO.md`