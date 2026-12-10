# The rectangular role of squares and the behavior of live monsters.

Date: 2026-11-23.

## Boundary confirmed

- Only visual models and performance animations of players and live monsters are replaced.
- No changes to maps, shops, buildings, weapons, mobile collisions, moving values, service-end logic or protocols.
- The original Mojang/Minecraft model, texture or other assets are not packaged; the original block style model is used for this project.

## Map

|Type of existing activity|New expression model|
| --- | --- |
|Player|Original square characters (blue, red, yellow)|
| `flying` |Black and purple square flying dragon monster.|
| `heavy` |A spider-like monster with red eyes.|
| `dog` |Frozen sheep-style monster.|

`client/presentation/minecraft_style_models.gd`. The model animation name returned from the plant was maintained as`idle`, ZXXQPH2QXZ, ZXXQPH3QXZ, thus reverting to the animation schedule of the existing ZXXQPH4QXZ; the first person stated that the local ZXXQPH5QXZ would be hidden to avoid the model mask camera.

## Authentication

- `tests/check_minecraft_style_models.gd`: Role parts, three sets of animations, first person's head hidden and three types of monster animation.
- `tests/check_first_person_head.gd`: Two first-person paths of the original bone model and the new square model.
- Godot Windows Desktop Export:`build/pixelgame-client-minecraft-style-check.exe`.

## Local development machine

- `PixelGameServer.exe`started a fixed development session into a four-grade 3 human slot.
- When a real person enters, the established quota rule automatically retains the three machines; when a real person increases, it automatically decreases, and when the last real person leaves, the automatic empty machine.
- The machine uses neutral default square characters; local players still use the skin of the square characters selected in the lobby.

## First and Third

- After the mouse is captured in the match, switch by F5 between the first name and the rear lens of the third person.
- The first person is said to use separate arms of squares that move with the rendering lens. The third person states that the right hand hanger using the role model, the model moves smoothly in the direction of the sight, and backslides remain oriented.
- The camera switches to the existing target camera. The third person claimed to project the same target on the screen to the star and to reduce the following distance when approaching the terrain or barrier.
- Reference is made to OpenFPS' camera space holdings, GDQuest's third person's smooth model shift. Using the role, weapons and animation resources of the project.
- `tests/check_player_presentation.gd`examines hand entry, tie point switching, targeting camera postures, smooth rotation, regression and standby.

## Free resource research

No third-party model files were incorporated into the warehouse. Follow-up actions that require the replacement of fine arts with external assets should be preferred to CC0 and the original licences should be kept prior to import: Kenny Blocky Characters (CC0, drive) and Quaternius Farm Animal Pack (CC0, sheep and animation) may serve as reference or basis for production.
