# Soccer Replay (Godot 2D)

A Godot 4.2 project that loads a soccer match replay from JSON and animates players and the ball at a fixed tick rate.

## Structure

- **scenes/field.tscn** – Pitch with lines and markings (center circle, penalty boxes).
- **scenes/player.tscn** – Single player (circle + jersey number); team color by `team_id`.
- **scenes/ball.tscn** – Ball graphic.
- **scenes/main.tscn** – Root scene: Field, Ball, Players container, and MatchController.
- **scripts/replay_loader.gd** – Loads replay JSON and exposes `ticks` and `players_meta`.
- **scripts/match_controller.gd** – Advances time by `tick_rate_hz`, applies each tick to ball and players.
- **data/sample_replay.json** – Example replay (tick rate, players, tick data).

## Replay JSON format

```json
{
  "tick_rate_hz": 10,
  "players": [
	{ "id": "home_1", "team_id": 0, "number": 7 }
  ],
  "ticks": [
	{
	  "t": 0,
	  "ball": { "x": 0, "y": 0 },
	  "players": {
		"home_1": { "x": -200, "y": 0 }
	  }
	}
  ]
}
```

- **tick_rate_hz** – Replay ticks per second (match controller advances one tick every `1/tick_rate_hz` seconds).
- **players** – List of `{ "id", "team_id", "number" }`; `id` must match keys in each tick’s `players` object.
- **ticks** – Each tick has `t`, `ball` (x, y), and `players` (id → { x, y }). Coordinates are in field space (origin at center).

## How to run

1. Open the project in Godot 4.2 (or compatible 4.x).
2. Run the main scene (`scenes/main.tscn`). It will load `data/sample_replay.json` and animate at 10 ticks per second.
3. To use another replay, set `replay_path` on the MatchController node or call `set_replay_path(path)`.

## Match controller

- Advances time in `_process(delta)` using `time_scale`.
- Emits `tick_advanced`, `replay_finished`, and `replay_loaded`.
- Spawns one Player instance per entry in `players_meta` and updates their positions each tick; ball position is updated each tick from `tick.ball`.
