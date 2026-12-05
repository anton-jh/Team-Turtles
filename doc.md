# Team Turtles 2023



## Setup

Each turtle needs a **furnace in slot 16** before joining. It is used as a compass (see below) and is
never dropped off at home. Slot 15 is the last storage slot: when it is used, the turtle goes home.

When joining, the turtle calibrates the compass at the spawn by placing the furnace above itself
(the block above the spawn is dug if it is solid).

The label is managed by the program (`<id>@<server>#<epoch>`). Do not change it while a job is running.



## Recovering after a restart

The turtle cannot ask where it is, so after a restart it works this out:

- **Position**: every move uses exactly 1 fuel, and fuel is saved together with the turtle's position.
  Fuel used since the phase started = moves done in this phase.
- **Facing**: the compass. The turtle places the furnace above or below itself, reads which way it faces
  (`turtle.inspectUp().state.facing`) and picks it up again. For `placeUp`/`placeDown`, CC:Tweaked always
  orients the placing fake player like the turtle, so the reading turns with the turtle.
  (`turtle.place` in front is not reliable for this.) The reading is calibrated at the spawn, where the
  turtle is known to face outbound. Only the turns after the last move are unknown, and the facing tells
  how many of those were done.

### Server crashes

Files on the computer are written immediately, but the world is only saved on autosave or a clean
shutdown. After a crash the world rolls back while the files do not.

- Every phase gets its own state file (`tt_state_<epoch>`, the last 50 are kept), and the epoch is also
  written to the label. The label is saved with the world, so after a rollback it names the state that
  matches the world.
- The server remembers every layer given to each turtle. A turtle that reports an older layer than its
  current one is given the layer it got after that one, so no layer is skipped.

### Safe writes

Files are written to `<name>.tmp` first and then swapped in, so a program stopped mid-write never leaves
an empty file. A complete `.tmp` file found on load is the newest version.



## Testing

Two tests run with plain Lua 5.1 from the repository root, outside Minecraft:

- `lua test/simulate.lua` runs the turtle 300 times in a mock world with random clean restarts and
  crashes (world rolled back, files kept). Each run must finish and mine every layer completely.
  Arguments: `[srcdir] [runs] [cleanProb] [crashProb] [seed]`; pass a seed to run one case with the
  turtle's output printed.
- `lua test/safe_write.lua` checks that a write cut off at any point never loses the file.

Both exit with status 1 on failure.



## Communication

### Requesting new layer

The request contains the current assignedLayer.
If a restart happens after the request is sent and state saved on server but before turtle gets response:
    Turtle will try again.
    Server can then see that the layer sent by the turtle is not the currently assigned one.
    Server simply repeats the response without assigning yet another new layer.
More generally, the server keeps the history of layers given to each turtle and answers an old layer
with the one that followed it (a crash can roll a turtle back past several answers).



## Misc

### Filter

`++` = allow all
`--` = deny all
`+t tag` = allow if has tag "tag"
`-t tag` = deny if has tag "tag"
`+n name` = allow if name = "name"
`-n name` = deny if name = "name"

A block that gets denied by an early filter could again be allowed by a later one.
The last filter that apply to the block is the one that counts.

**Example**:
```
--                          Deny all
+t c:ore                    Allow ores
-n minecraft:copper_ore     Deny copper ore
```


## Wishlist

### Handle indestructible blocks

- Bedrock
- End portal frame

If turtle gets blocked by indestructible block, abandon current layer.
If the block is in the corridor, error.


### Handle chests

Empty chest before mining it.



## TODO

