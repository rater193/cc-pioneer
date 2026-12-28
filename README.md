# Pioneer Colony 0.4.1

For a CC:Tweaked Crafty Mining Turtle with a diamond pickaxe. Reserve the mining area, put an empty chest above the founder and another behind it, and keep the surrounding chunks loaded. Back up your world before testing. The turtle can dig and place blocks.

## Installation

Run this in the founder shell with HTTP enabled.

```
wget run https://raw.githubusercontent.com/rater193/cc-pioneer/main/041.lua
```

This single download includes the entire program. The installer checks Lua syntax before installation. It preserves existing startup scripts and saves recognized older versions as /pioneer-before-04.bak. Run pioneer manually if you already have a custom startup.

## Offline installation

Copy 041.lua to the founder and run 041. It contains the same program and requires no network connection.

## Recover a child stopped at the 0.4 upgrade check

Leave both turtles in place. Run the installation command on the docked child at its shell while the founder is waiting. Keep the chest and coal in the child inventory. The installer preserves the child identity and backs up the old program. The child should refuel and wait for the founder signal.

To pass the fix to future children, update the founder with the same command while it is stationary at home. If already partway through commissioning another 0.4 child, that child may also need the update. Do not interrupt a moving turtle.
