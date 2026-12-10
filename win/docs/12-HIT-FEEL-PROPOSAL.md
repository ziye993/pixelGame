# Repression proposal

Status: Achieved by end-of-text default. Tables now`win/client/presentation/hit_feel.gd`, trigger before ZXXQPH1QXZ sends ZXXQPH2QXZ. The settlement of injury, agreement and repulsion remained unchanged.

When the range was "a bloody part of the bullet," the shooter immediately saw four things: red injury figures going up, light shock on the screen in the direction of the hit, a colored character shot, a short effect at the point of contact. How the damage will be settled, whether people will be pushed back or whether the bullets will fly.

The man in the diagram is drawing a description of the action, not a model in the game. The last pixels are taken from other games to see what it looks like.

## What's missing now?

The bullet already counted the damage.`win/client/prediction/local_combat.gd`hand over ZXXQPH1QXZ and ZXXQPH2QXZ when he hits the living person.`win/client/main.gd`'s ZXXQPH4QXZ was then sent out with ZXXQPH5QXZ. There was no drift, no shock screen, no hit colour, no fire.

Every frame of the camera is repositioned by`temporary_view.gd`. The default third person states: height 14, after pulling 16, angle -30 degrees, vertical vision 65 degrees, looking forward 1.8. The first person is called another place. The`main.gd`in`_camera_correction`is a prediction error that pulls back the character, not the shock screen, and can't shake it.

The weapon's basic injury was written in the`win/server/src/slice.rs`weapon watch.`win/baseline/rules.txt`states that the official value is based on ZXXQPH2QXZ, which is not currently available under ZXXQPH3QXZ. The table in the code is presented below for this purpose. When you really play it with post-settlement injuries, don't write the weapon id to death.

|Weapons|Basic injuries|Speed of launch (shot/sec)|
| --- | ---: | ---: |
|Submachine guns| 5 | 10 |
|Pistol.| 10 | 1 |
|Rifles| 20 | 3.333 |
|Shots, single.| 40 |Five, six.|
|Knife.| 50 | 4 |
|Sniper.| 110 | 0.4 |
|One-headed shotgun.| 200 | 5 |

Remote injuries are reduced by up to 60 per cent, rounded to at least 1 when greater than 0. The final integer is viewed by the shock screen, the number size, the size of the spark.

## What do you want from a single hit?

Opened in:

- Cobo Makes Gomes, How to make commbat feel good, 2026-10-02, 2026-10-23 Update: <ZXQPH0XZ>
- Same author, Screen Shake in games, for the same period: <https://cobomakesgames.com/blog/screen-shake-in-games/>
- Client Repression Project 2026: <https://blog.lonae.com/posts/2026-L0BdaD>

Retrieving summary, not paragraph-by-paragraph: 2D justice list for MEKAI, tasting hand notes for UhiyamaLab, tasting guide for harmonics, Phaser feedback for PlumePHP. The sections in the summary are consistent with the text, so that the individual figures in a given section are not treated as necessarily copied below.

These passages are repeated in the data:

|Channels|It tells the player what?|Common duration|What do we do this time?|
| --- | --- | --- | --- |
|Number of injuries|How many?|600-1200 milliseconds|Do it.|
|Snippet flash / colour|Who did it?|About 50-130 milliseconds|Do it.|
|It's hit.|Where and from?|About 140-200 ms|Do it.|
|Earthquake|How much is this?|About 80-200 milliseconds, range about 2-10 pixels|Do it.|
|Sound hit|If you don't have eyes on the target, you'll know you hit him.|100-500 milliseconds|I'm not gonna do it. I'm not gonna do it.|
|Hey, frame.|Give your eyes a shot, and some of them will be read.|Ordinary attack is about 30-70 milliseconds.|Not yet. No global scaling|
|Fight back.|The power is on each other.|About 100 milliseconds short slide|Don't do it. It'll change position and the next shot.|
|The handle shakes.|The body can feel it.|50-200 milliseconds|Don't do it.|

Mythia's got these under pressure and wrote their own measurements: The frame of the sword is 4 frames, 60 frames down about 67 milliseconds; it's hit in 8 frames, about 133 milliseconds; it's a common sword that moves the picture to a maximum of 1.6 world units, about 3 pixels on 1280 x 800; it's much smaller, at 0.6 units. They made it clear that the shock screens were only moving images and that the sights, roles and collisions were in place; that only the strongest was left at the same time; and that the setting could be turned off. The frame only stopped taking part in the character pose and did not call Godot's`Engine.time_scale`.

This is consistent with the multi-person structure of the project. Local clients calculate their own ballistics and service end reuse results. If you stop the whole game, the other players, the network and the interface will be together. So this time, even if the frame were to be added later, it would be a stop to the role-hit pose.

## The time of the hit.

Four things started in the same frame confirmed by the hit. The shooters did not wait for the service package.

[Four times of feedback] (hit-feel/06-timeline.png)

|Time|What happened.|
| --- | --- |
|0 milliseconds|Numbers appear at the top of the head and zoom in; characters enter warm white; sparks explode at point of contact; seismic screens accelerate from 0 degrees|
|23-32 milliseconds|The shock screen reaches its peak. The pistol is about 3.2 pixels. The sniper was caught in 10 pixels.|
|45 milliseconds|Color shift from warm white to red|
|110 milliseconds|Role Color Back|
|140 milliseconds|The sparks are gone.|
|About 200 ms|The shock of the blow goes back to the negligible range.|
|480-680 milliseconds|Numbers fade and disappear.|

Empty guns, walls, shop casings, injuries are 0, and four things are not played. Wood boxes, trees, bricks, ironOre were not broadcast this time.

## Number of injuries

[Hit-feel/01-damage-number.png]

The numbers are based on the existing enemy blood strip red:`Color(0.95, 0.16, 0.14)`, approximately ZXXQPH1QXZ. Draw 2 pixels to the black side to avoid the loss of grassland and the sky.

It's painted on the screen, and it doesn't make a stereo that's crooked with the world. Positions are used to drop the top of the role on the screen and move up. So "up" is above the screen and doesn't tilt at the angle of the lens.

|Item|Value|
| --- | --- |
|Start|0.85 height above the bottom of the role; 1.2 m when height is unknown|
|Move Up|72 pixels down 1080p, zoom in 1080|
|Slow|`72 * (1 - (1 - t) ^ 3)`, before and after|
|Spread out around.|When each number is generated, take it once in ±8 pixels, and not change it again.|
|Zoom In|1.35 times, 90 milliseconds back 1 times|
|Life expectancy|680 ms; final 200 ms transparency received 0 from 1|
|Character|22 pixels below 1080p when the settlement injury is less than 50; 32 pixels when greater than or equal to 50|
|It's also there.|Sixteen at most. Recycle the old ones when they're full.|
|Contents|The whole number after settlement is not the basic injury on the weapon card.|

The same target was shot in 90 milliseconds: no new number, add the number of injuries that are still floating, and zoom in again. The numbers go from where they've gone to, and they don't jump back. Six shotguns were struck on the same person, thus showing a sum instead of six folds.

Only this client who shot showed his own number.

## Scattered Colour

[Hit-feel/02-hit-tint.png]

In public practice, the frame that was struck turned the role into pure white or white colour, since pure colour was most visible in a chaotic context. You're asking for color bias, so do it in two, not always red:

|Time|Colour|Transparency|Role|
| --- | --- | --- | --- |
|0-45 ms|`Color(1.0, 0.93, 0.84)`Warm White| 0.72 |Let's get "who's hit."|
|45 – 110 milliseconds|`Color(0.95, 0.24, 0.18)`Red| 0.50 |Leave the color you want.|
|110 milliseconds|Remove the cover.| 0 |Back to the original pattern.|

This is achieved by adding a layer to the role ' s own grid, without changing the shared material. When the material is changed, all the materials on the field will change colour along with the models. Cover does not project, does not write collisions. 110 milliseconds to clear the overlay.

The next client can't see the colour this time. The protocol list contains`damageEvent`, a name that is allowed by the service, but the current code does not find the place to send it. No agreement was reached on the first edition.

## It's hit.

! [Orange blast point at point of contact] (hit-feel/03-hit-vfx.png)

The number of sparks and injuries is different colours. The numbers are red, the sparks are warm white cores and orange short marks to avoid a lump of red.

|Item|Value|
| --- | --- |
|Location|The plane coordinates of the cell where the character is located, with a height of 0.55 times the height. Not at the bottom.|
|Direction|The direction of this bullet. Short marks follow the direction they come.|
|Composition|1 warm white core`Color(1.0, 0.95, 0.82)`, 8 orange short marks ZXXQPH1QXZ|
|Length|`0.25 + 0.04 * sqrt(settled damage)` meters, clamped between 0.35 and 0.90 meters|
|Life expectancy|140 milliseconds, linear reduction and change Light|
|Materials|No light, fold, no projection, no bullet.|
|Number|The pool's 24. The same frame hits the same target only once.|

By this length: pistols at about 0.38 metres, rifles at around 0.43 metres, knives at about 0.53 metres, snipers and sole heads at 0.90 metres.

Shots fired. The fire was another thing, placed on the person who was shot, not on the gun.

## Earthquake

The shock screen was kicked in the direction of this bullet screen and pulled back. It's not every frame quivering randomly.

In the original version of Mythia, the random double-axis vibrating was replaced by "the first frame, in the direction of the blow, and only the strongest one." Their common swordsmanship is about three pixels. The sniper of this project can reach 10 pixels because 110 points and 10 points of the pistol, if they shake, the heavy weapon has no weight. Larger than that will start blocking the view, so 10 pixels is the upper limit of the exit.

### Formula

The number of seconds passed after the launch was`t`. The symbolic pixel deviation in the direction of the blow is:

```
offset(t) = A * sin(2π * f * t) * exp(-λ * t)
```

`t = 0`is 0, so the shot stopped and the next one was kicked out. It's the first foot in the opposite direction of the bullet on the screen, like sitting back. The negative value is the one that goes through the pullback. It's smaller than the first foot and disappears.

Peak pixels are determined by injury, then reverse`A`:

```
Peak = clamp (3.2 * sqrt(settlement injury / 10), 2, 10)
A = peak / offset_shape(t_peak)
t_peak = atan(ω / λ) / ω
ω = 2π * f
```

`3.2`is the peak pixel at 10 points of the pistol. The square is designed to separate 5 and 10 points, while not allowing 200 points to be 20 times more. Ten to 200 points, the linear will be 20 times more, the squared is about 4.5 times, and it will be caught by the ceiling of 10 pixels.

Frequency and decay are in three tranches according to injury. The light, the fast, the heavy, the long.

|Trail|Settlement of injuries|f (Hels)| λ |Peaks appear.|
| --- | --- | ---: | ---: | ---: |
|Light| ≤ 12 | 9 | 16 |22.9 ms|
|Medium| 13–45 | 7.5 | 13 |27.6 milliseconds|
|Heavy| ≥ 46 | 6 | 14 |32.2 milliseconds|

In the absence of armour, with an attack factor of 1:

|Source|Settlement of injuries|Trail|Peak Pixels| A |
| --- | ---: | --- | ---: | ---: |
|Submachine guns| 5 |Light| 2.26 | 3.392 |
|Pistol.| 10 |Light| 3.20 | 4.797 |
|Rifles| 20 |Medium| 4.53 | 6.723 |
|Sniper.| 40 |Medium| 6.40 | 9.507 |
|Knife.| 50 |Heavy| 7.16 | 11.986 |
|Sniper.| 110 |Heavy| 10.00 | 16.751 |
|One-headed shotgun.| 200 |Heavy| 10.00 | 16.751 |
|All six of them hit the same guy.| 240 |Heavy| 10.00 | 16.751 |

The armour will lower the settlement damage and the peak will drop. The same applies to birth reduction factor 0.3. For example, a sniper was shot at 60% of the wound, settled at 44 to the middle, peaking at about 6.7 pixels, not 10.

[Hit-feel/04-screen-shank.png]

Pistols,`A = 4.797`,`f = 9`,`λ = 16`, in pixels:

|milliseconds| 0 | 16 | 33 | 50 | 80 | 120 | 160 | 200 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
|Offset| 0 | 2.92 | 2.71 | 0.67 | -1.31 | 0.34 | 0.14 | -0.19 |

Sniper,`A = 16.751`, ZXXQPH1QXZ,`λ = 14`:

|milliseconds| 0 | 16 | 33 | 50 | 80 | 120 | 160 | 210 | 260 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
|Offset| 0 | 7.60 | 10.00 | 7.91 | 0.69 | -3.07 | -0.44 | 0.88 | -0.16 |

The pistol is about 120 milliseconds away. The sniper's visible back and forth to about 200 milliseconds. The little wave after 200 milliseconds has been below 1 pixel.

### How do you switch pixels to cameras?

The default lens is 20.554 meters from the point of view. The vertical vision is 65 degrees, and the visible height of this distance is 26,188 metres. Godot's new`Camera3D`did not change ZXXQPH1QXZ. The default height is maintained, so 65 degrees is a vertical view.

|Visual height|1 pixels of rice|
| --- | ---: |
| 720 | 0.03637 |
| 1080 | 0.02425 |
| 1440 | 0.01819 |

Under 1080p, the peak of the pistol is 3.2 pixels equal to 0.078 m on the surface; the sniper 10 pixels equals 0.243 m. This number of metres is used only for replicating images and is recalculated to actual visual heights and cannot be written to die 0.02425.

Direct to project the speed of the bullet on the screen. When the projection is too short, such as when the bullet is flying to the lens, it is replaced by a small back seat in the vertical direction of the screen, still using the same curve.

### Something you can't shake.

[het-feel/05-shank-does-not-move-aim.png]

The right figure is zooming in. It's not that big. The superstar and mouse selection must use a camera without bias.`ground_point`and ZXXQPH1QXZ are now reading the only ZXXQPH2QXZ. If you change the location of the camera directly or`h_offset`, the cells will be biased in 100 milliseconds of the shock screen. The 1080p below the 10 pixels is about 0.24 meters, which is close to a quarter.

Therefore, the deviation should be added to a camera that is only responsible for imaging, or added to the image smoothing without prejudice.`_aim`rewrites this camera every frame, and the deviation must be folded after rewrite, or it will be removed.

Do not add offset to`_camera_correction`. That vector is added to the character display position, and it's slipped.

First person multiplies `A` by 0.45 and does not roll the camera. First-person roll gets dizzy easily. Third person uses `0.4 * (peak pixels / 10)` degrees, or zero. The default proposal is that third person does not roll. It only translates, which removes one source of dizziness.

### How do you merge?

Only the stronger one at the same time.

- The projectile hits the same target in the same frame: the damage increases first, then the peak is calculated, and the spark explodes only once.
- Several people were hit in the same frame: the shock screen took the largest of them. Numbers, colours and sparks remain individual.
- The new one is no stronger than the one that is being broadcast, and the current deviation is more than 40 per cent of this peak: discard the new one, not fold it up.
- Otherwise, you will not be allowed to jump back into the center of the scene until it is now off the map.

Submachine guns are fired every 100 milliseconds at a single-shot peak of 2.26 pixels. By the rules above, it does not add the screen to the red line. The rifle was rounded every 300 milliseconds, the first light-medium shock screen was over and the next one could be kicked normally again.

Sets to leave a coefficient,`0`closed, ZXXQPH1QXZ half, ZXXQPH2QXZ is the above table. Default`1`. There are no ready-made video settings pages, and the first version does not make new menus. It simply places coefficients in the expression script, which can be closed.

## Who can see that?

|Effects|The shooter.|The person who was shot.|The guy next to you.|
| --- | --- | --- | --- |
|Number of injuries|I can see it.|This edition is not shown|Do Not Show|
|Earthquake|I can see it.|It's okay.|It's not.|
|Colour bias|I can see it.|I can't see it.|I can't see it.|
|Hit the spark.|I can see it.|I can't see it.|I can't see it.|

The last three rows have to be seen together, and they have to broadcast the hits. That's a change of protocol, not this time.

## Do not do it explicitly.

- Do not change`local_combat.gd`injury, range, hit radius.
- No repulsion, no change in the coordinates of the hit part.
- Do not set`Engine.time_scale`to zero or very small. It freezes the interface, other characters and the bullets that the frame is still flying.
- No such feedback is given to wooden boxes, trees, walls, empty guns.
- Do not put pixel characters, cut marks or fonts in the reference chart in the game.

## Online live reference

The next four are images from Mytheia's public article, captured in 2026-11-23. The article address is the link to the first two Cobos. They are pixels overlooking close warfare and are not a third-person view of the project; they are used to see what visible parts are in the hit.

[Mytheria Hit Reference] (hit-feel/07-reference-mytheria.png)

Three simultaneous objects can be seen at the top and bottom of the left: a short cyanide cut, white light at the point of contact, a number with a black side on the top of the head. Before the top right wave, the enemy was still blue and green. The bottom left was the frame, the enemy was flashed in white and the numbers were ejected. The article writes that this layer of flashing is beige and lasts about 8 frames; numbers and cut marks follow this layer.

Their screens don't appear in the static screens. It's normal. The article gives a curve of zero for the first frame, then about one and a half times in the direction of the blow, and the normal sword does not exceed about 3 pixels, or 60 milliseconds. The curve of the project is the same principle, but the peak is stretched by the injury of the gun.

The original image is on`win/docs/hit-feel/refs/`. These maps are for this acceptance only and are not packaged as game resources.

## Recommended access points

Show script to client. The trigger point is the loop in which`main.gd`has obtained ZXXQPH1QXZ and has not sent ZXXQPH2QXZ. Multiple results from the same frame are combined with`target`and then played.

If you fail to play or if the object is insufficient, you skip the performance and send the original`clientImpact`.

## I'm asking you to check the receipt.

We need you to order these five before we get there. I'll do the first sentence of every article before it's fixed.

1. The colour is "45 milliseconds warmed white and then 65 milliseconds red". If only you were red, you'd get rid of it.
2. The number of injuries can only be seen by the shooter. The hit man doesn't see red.
3. Bystanders don't see sparks and colours. Let's see, we'll have another agreement change.
4. No frame. If you want, only 40 millisecond positions will be put in place for settlement damage greater than 50, and game time will continue.
5. This batch didn't hit the sound. The sound effect is the other half of the information that fits into the sound file.

A comparison can be made between:

- Pistols hit people: about 22 pixels in red, moved upwards, disappeared within 680 milliseconds; the role was red before red; there were orange sparks in the chest; the picture peaked at about 3 pixels, and the spot was not biased.
- Snipers hit people: about 32 pixels in red; the spark is bigger; the picture peaks at about 10 pixels and recovers within about 200 milliseconds.
- Six shotguns hit the same person: one aggregate number, one spark, one shock screen, with a peak of not more than 10 pixels.
- Submachine guns were fired continuously: the images were kept light and not added to the sniper range.
- It's empty. It's a wall.
- First person: The shock is about 0.45 for the third person and the lens is not rolling.
- Set the seismic coefficient to 0: only numbers, colours and sparks.

## Enhance the record of the release

- The first person's stroke was increased to 0.78 times the original third person's curve. The firing was followed by a short back seat, and the total deviation was limited when the firing and the impact were folded. Both only serve to render the camera.
- Local players display an oblique impact mark when they have a ballistic impact. The living value in the snapshot drops, triggering flashes, scattered sparks and nearby hearsay.
- The target position was suspended at or above 50 points, approximately 45 milliseconds, and the original play speed was restored. The battered player saw a short red light on the edge of the screen and heard an independent sound of injury.
- Use local synthetic short sound effects. The sound of light and heavy gunfire, volatilization, empty cartridges, hits and injuries are distinct. Medical sub-machine guns reproduce existing sub-machine gun models.
- `check_hit_feel.gd`overwhelms protometric feedback, reboot positions, activity snapshots without weight, back seat and aim isolation, and audio data. Passed headless and OpenGL tests.
