# Desarrollo

## Stack
- Motor: Godot 4.3+ (Forward+)
- Lenguaje: GDScript
- Plataforma objetivo principal: Windows

## Estructura
- `autoload/NetworkManager.gd`: red/lobby/seed compartida.
- `scripts/world_generator.gd`: generación de terreno y biomas.
- `scripts/terrain_manager.gd`: chunks, colisión y agua.
- `scripts/player.gd`: jugador, input, combate, uso de items, interacción.
- `scripts/hud.gd` + `scripts/crafting_ui.gd`: UI/HUD/crafteo.
- `scripts/item_database.gd`: definición de items.
- `scripts/crafting_system.gd`: recetas y validación de crafteo.
- `scripts/npc.gd` + `scripts/npc_spawner.gd`: NPCs por rol.
- `scripts/enemy.gd` + `scripts/boss_spawner.gd`: enemigos/bosses.
- `scripts/animal.gd` + `scripts/animal_spawner.gd`: animales terrestres/acuáticos.

## Convenciones
- Comentarios en español.
- Grupos Godot para desacople (`player`, `hud`, `enemy`, `animal`, `npc`, etc.).
- Evitar acoplamiento fuerte entre sistemas; usar grupos y `has_method()`.

## Notas técnicas
- El zombi usa animación `Running_Crawl` y un ajuste in-place para evitar desplazamiento por root motion.
- El crafteo está restringido por rol de NPC.
- Guardado local en `user://savegame.json`.

## Ejecutar en modo editor/headless (comprobación)
Ejemplo (Windows, Godot 4.6.3):

```powershell
& "H:\Godot\Godot_v4.6.3-stable_win64_console.exe" --headless --path "D:\proyectos\zurbibal" --editor --quit
```

## Exportación
- Presets en `export_presets.cfg`.
- Los binarios/exportaciones locales (`.exe`, `.zip`, `build/`) están ignorados por `.gitignore`.