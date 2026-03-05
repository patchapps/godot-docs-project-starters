# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

"Squash the Creeps" — a 3D Godot 4.6 game (GDScript, Forward+ renderer). The player moves and jumps to squash randomly spawning enemies for points. This is the finished version of the official "Your first 3D game" tutorial.

## Running the Project

Open in Godot 4.6 editor or run from CLI:
```
godot --path .
```

## Architecture

Four GDScript files make up the game logic:

- **Main.gd** — Game controller. Spawns mobs on a timer along `SpawnPath`, wires mob `squashed` signal to `ScoreLabel`, handles retry on player death. Has a compatibility path for `gl_compatibility` renderer (shadow quality + light energy adjustments).
- **Player.gd** (`CharacterBody3D`) — Handles input (`move_*`, `jump` actions), physics movement, gravity, and mob squashing via collision detection. Emits `hit` signal on death.
- **Mob.gd** (`CharacterBody3D`) — Initialized with spawn position and player position, picks random speed/direction (±45° from player), auto-frees on screen exit. Emits `squashed` signal.
- **ScoreLabel.gd** (`Label`) — Increments and displays score when connected to mob's `squashed` signal.

## Key Conventions

- Physics runs at 120 ticks/sec with Jolt Physics engine and physics interpolation enabled.
- Three physics layers: player (1), enemies (2), world (3).
- Input actions: `move_left`, `move_right`, `move_forward`, `move_back`, `jump` (keyboard + gamepad).
- `MusicPlayer` is an autoload scene (background music singleton).
- 3D models are in `art/` as `.glb` files (exported from `.blend`); Blender import is disabled in project settings.
