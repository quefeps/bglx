# Premade scripts

The core is engine2-wide. This folder is for scripts that belong to one game.

Nothing here is loaded automatically. Pass the folder to the packer:

```bash
bglx inject g2041.zip -o g2041-bglx.zip --script premade/g2041
```

Layout:

```
premade/
  template/
    init.lua
  g2041/
    init.lua
```

Use the game id as the folder name. Keep packet names, GUI asset paths, map
names and key names inside that folder. If a helper is useful in more than one
game, move it into the core only after it no longer mentions a game id.

The template is a starting point, not a cheat. It registers one toggle and one
action so you can see the panel and key flow.
