# Sound Garden style guide: lush storybook realism

**Draft 1.** The test glade (`scenes/test/style_glade.tscn`) is the reference
scene for this guide. If the guide and the glade disagree, the glade is right
until someone updates the guide.

## The idea in one line

A world that *sounds* alive: soft, rounded storybook shapes made of believable
materials, lit by warm low sunlight against cool shadow, where every glow is a
musical note.

We want the warmth and density of the best stylized-realism games (rich
foliage, real-feeling moss and stone, golden light through mist), but Sound
Garden's own identity comes from music. We never copy another game's
characters, creatures, props, architecture or palettes. When in doubt, ask
"how would this *sound*?" and design from that.

## Shape language

- **Rounded like a struck bell.** Big forms are soft and full: rocks are
  rounded with a few broad, softened facets (never sharp, never noisy);
  mushroom caps are bell shaped; tree crowns are puffy clumps.
- **Spirals like a violin scroll.** Curls recur at small scale: fern
  fiddleheads, the twist in songwood trunks, the top of the Music Seeker's
  staff, the coil of her bun.
- **Rhythm in repetition.** Group things in musical numbers: 3, 5 or 7
  (a triad, a pentatonic, a scale). The scrollfern has 7 fronds.
- **Big, medium, small.** Every view has one hero shape (a songwood, a
  boulder), a few medium ones (rocks, giant bellcaps) and lots of small
  detail (grass, ferns, pebbles, motes). Leave quiet space (the path, a
  clearing) so the eye can rest.
- **Proportions are gently exaggerated, not cartoon.** Trunks a little
  thicker, roots a little more flared, mushrooms a little bigger than life.
  Characters have slightly larger heads and eyes, real-world bodies.

## Palette

Think in sRGB. Glows always come from the note colours in
`GameState.NOTE_COLORS`, so a glowing thing tells you which note it belongs to.

| Role | Colour | Hex |
|---|---|---|
| Sun / key light (golden hour) | warm gold | `#FFC780` |
| Shadow and ambient tint | cool teal-blue | `#0F1C26` (lifted shadows) / sky `#4D78B8` |
| Foliage, shadowed | deep moss | `#1A381A` |
| Foliage, sunlit | spring green | `#80AD33` |
| Foliage variation | golden yellow-green | `#C7B840` |
| Moss and ground | olive moss | `#6B8529` / `#2B4014` |
| Stone, lit / in shadow | warm grey / cool slate | `#948C80` / `#4D5761` |
| Bark | dark umber / grey-brown | `#21170F` / `#735943` |
| Path | packed warm earth | `#94734F` |
| Accent petals | blossom pink | `#FFCCDB` |
| Glow: songwood pods | note E, gold | `#FFE052` |
| Glow: bellcap gills | note A, indigo / B, violet | `#7A8CFF` / `#D980FF` |
| Glow: the Seeker's crystal | note G, sky blue | `#59D9FF` |

Rules:
- **Warm light, cool shadow.** Never grey shadows: they lean teal-blue. The
  colour grade (`adjustment_color_correction`) lifts blacks toward teal and
  warms the highlights.
- **Saturation lives in the midtones.** Lit foliage and glows are the most
  saturated things on screen; shadows and far distance are softer and hazier.
- **Glow is rare and musical.** Only note colours glow, and only on things
  that make or hold music (pods, gills, crystals, runes, fireflies).

## Materials

- **Believable, not photographic.** Every surface has a clear material
  read (moss is soft and matte, stone is cool and dense, leather is smooth
  with sheen, fur is fluffy at the rim), but detail is broad: big shapes of
  colour first, fine noise second, never busy micro-detail.
- **Moss on the up sides.** Rocks, roots and trunks get moss where rain
  would land and where they meet the ground.
- **Ambient occlusion everywhere things touch.** Baked into vertex colours
  in Blender (R channel) and used by every glade shader, plus SSAO.
- **Translucency on thin things.** Leaves, grass, fern fronds, petals,
  mushroom caps and ears let light through when the sun is behind them.
- **Fabric and leather on characters** read through colour blocks and
  trim (teal piping, gold buckles), not texture noise.

## Lighting

- **Low sun.** The key light sits 5° to 20° above the horizon, usually
  behind or to the side of the subject so leaves, grass and hair glow at
  the edges. A weak cool fill from the camera side keeps faces readable.
- **Atmosphere is part of the light.** Volumetric fog with forward
  scattering (anisotropy ~0.6) turns the sun into shafts through the
  canopy; a low ground mist sits in hollows; distant trees fade into warm
  haze (aerial perspective).
- **Global illumination.** SDFGI on, so light bounces green under the
  canopy and warm off the path.
- **Bloom only on emissive things.** Glow threshold above 1.0, so foliage
  never smears; only note-coloured glows and motes bloom.
- **Three moods** (keys 1 to 3 in the glade): Morning mist (soft, cool,
  dense fog), Golden hour (the default look), Dusk (low red sun, the note
  glows and fireflies take over).

## Foliage and density

- **Layer it.** Ground cover (grass clumps, clover, moss) → mid layer
  (ferns, mushrooms, rocks) → canopy (songwoods). Every layer touches the
  next: ferns around rock bases, mushrooms at tree roots, grass up to the
  path edge.
- **Clump, don't sprinkle.** Scatter by noise so grass and ferns gather in
  drifts with bare patches between.
- **Canopies are volumes.** Leaf clusters use soft spherical normals so a
  crown lights as one round shape, then breaks up at the edges.
- **Everything moves.** One wind field (`glade_gust`) drives grass, ferns,
  leaves and trunks in rolling gusts. Trees bend from the root, leaves
  flutter on top, and nothing moves in perfect unison.
- **Air is full.** Drifting pollen by day, fireflies at dusk, a few falling
  petals.

## Characters

The Music Seeker sets the standard: storybook proportions (slightly larger
head and eyes), a strong silhouette (bun, hooded cape, staff), a limited
costume palette (blue, white, brown leather, teal trim, gold) and a single
glowing accent in a note colour (the staff's crystal).

## Technical notes

- Renderer: Forward+. Glade shaders live in `shaders/glade/`; they read
  vertex colours as data (R ambient occlusion, G wind weight, B variation /
  path mask, A glow mask).
- Assets are made in Blender by script (`art/blender/`) and exported as
  `.glb` to `assets/glade/`, so the game opens without Blender installed.
  Godot swaps materials by name (`scripts/test/glade_dresser.gd`).
- Performance has not been tuned yet: the glade is a look test. Before this
  look goes into a real region it needs LODs or impostors for the trees,
  visibility ranges on the grass and a check on the Low/Medium settings.
