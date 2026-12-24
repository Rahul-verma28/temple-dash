class_name Cfg
extends RefCounted
## All tuning numbers live here. 1 unit = 1 metre.

# Track: straight segments joined by sharp 90 degree corners the player must swipe to take.
const LANE_WIDTH := 2.0
const PATH_HALF_WIDTH := 3.1        # walkable half width (3 lanes)
const WALL_WIDTH := 0.55            # low stone rail on each edge
const SEG_MIN := 62.0
const SEG_MAX := 110.0
const VIEW_AHEAD := 190.0
const TURN_WINDOW := 15.0           # how far before a corner a turn swipe is accepted
const CORNER_CLEAR := 18.0          # no obstacles this close to a corner
const AFTER_CORNER_CLEAR := 24.0    # no obstacles this far past a corner (camera is turning)
const CORNER_DECOR_CLEAR := 14.0    # no scenery this close before a corner (camera swings there)
const SAFE_START := 70.0            # no obstacles at the start of a run
const TEXTURE_UNITS := 3.2         # metres per repeat of the path texture
const CLIFF_UNITS := 9.0            # metres per repeat of the cliff texture
const DECOR_RANGE := 170.0          # scenery further than this is not drawn

# Look
const SKY_EXPOSURE := 1.35
const SHADOWS := true

# Speed
const BASE_SPEED := 11.5
const MAX_SPEED := 25.0
const SPEED_DIST := 2600.0          # metres over which speed climbs about two thirds of the way to max
const BOOST_MULT := 1.6

# Runner
const GRAVITY := 28.0
const JUMP_VELOCITY := 9.6
const SLIDE_TIME := 0.85
const PLAYER_HEIGHT := 1.8
const SLIDE_HEIGHT := 0.9
const PLAYER_HALF_WIDTH := 0.4
const PLAYER_HALF_LENGTH := 0.45
const LANE_LERP := 17.0             # lane spring frequency (rad/s): ~0.25 s sidestep

# Chaser
const CHASE_NEAR := 2.9             # gap when the beast is right behind you
const CHASE_FAR := 28.0             # gap when it has fallen back off screen
const CHASE_INTRO := 2.5            # seconds it stays close at the start
const STUMBLE_TIME := 7.0           # a second stumble within this time gets you caught

# Power-ups and revive
const MAGNET_TIME := 9.0
const BOOST_TIME := 5.0
const SHIELD_TIME := 8.0
const REVIVE_COST := 50
const REVIVE_INVINCIBLE := 2.5
const COIN_SCORE := 10
const DIST_SCORE := 10
