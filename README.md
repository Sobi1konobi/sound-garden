# Sound Garden: Regions I to IV

A playable Godot 4 demo of the first four regions of *Sound Garden*:
the Verdant Forest (C major, the Flute), the Floating Highlands
(G major, the Harp and the lost note F♯), the Forgotten Swamp
(B minor, the Violin) and the Ocean of Echoes (A major, the lost note G♯).

## How to run

1. Install **Godot 4.3 or newer** (tested on 4.7.2) (standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, and pick the `project.godot` file in this folder.
3. The first time it opens, Godot imports the fonts and shaders (a few seconds).
4. Press **F5** (or the ▶ Play button) to run.

The renderer is **Forward+**, which the volumetric god-rays and the Silent
Grove's fog need. Everything else works on any recent GPU. If it runs slowly,
lower **Settings → Quality**.

## What's in the demo

**Castle Keep Studios intro.** Each time the game launches, a short studio
ident plays before the title: a golden castle is drawn stroke by stroke under a
starry sky, its keep window lights, a red banner unfurls and notes drift up
while "CASTLE KEEP STUDIOS" rises in, all to a harp-and-bells sting. Any key or
click skips it.

**Main menu.** The yellow floating notes now drift in three layers of depth
over a slideshow of the regions you have discovered. Slides pan and zoom
slowly and cross-fade into each other. A new region's slides are taken
automatically the first time you enter it. A small note marker glides to the
highlighted menu item. The Travel list lets you jump straight to any region
you have restored.

**Display settings.** The game starts fullscreen. Settings → Display chooses
Windowed, Fullscreen or Exclusive fullscreen, and Resolution chooses the size.
In fullscreen a lower resolution renders the 3D scene at that size and
upscales it with FSR, which helps on slower PCs. When the game runs inside the
Godot editor's Game tab, these options are greyed out; the project runs in its
own window by default.

**Map and minimap.** The minimap shows only ground you have explored. The rest
stays under a soft fog that clears as you walk, and it remembers what you have
seen between sessions. Press **M** for the full map: a parchment chart of the
region with landmarks (shown as "?" until you find them), notes you have
already revealed, your position and how much you have explored. Scroll to zoom,
drag to pan, M or Esc to close.

**Loading screens.** After the studio ident the loading screen is black, and
instead of a bar an instrument plays itself in gold line art while the world
is built: the flute's holes puff notes, the harp's and the Sky Lyre's strings
are plucked and shimmer, the violin's bow saws across its strings, and a sea
shell horn sends out rings of sound. Each loading screen starts on a random one
and hands over to another every few seconds; loading fills it with light from
the bottom up. The world is built in small slices (about 10 ms a frame) so the
animation keeps moving; the Traveler's body is worked out on a background
thread; and the GPU's heavy first-time shader work is done up front, while the
screen shows only the title, before the instrument fades in.

**Day and night.** A full day lasts 20 minutes (about 13 of daylight, 7 of
night) and carries on across saves. The sun rises, crosses the sky and sets
along each region's own sun path, with warm sunrises and sunsets; then the
moon rises opposite it, with stars, a faint band of the galaxy and moonlit,
blue-grey clouds. At night the world takes the night palette: foliage turns
deep blue-green, mushrooms glow electric blue, flowers and blossoms glow
lavender and pink, musical plants turquoise, the Lumen Drifters gold, enemies
wear glowing purple and cyan rings, and silver motes drift in the air. Every
place on the map lights up with a ring of luminous caps, hovering motes and a
soft light, and the puzzles' runes shine brighter. A soft moonlit glow follows
the Traveler. Under the sea the night simply darkens the water and brings out
its glow. (Debug: **L** skips to the next sunrise, noon, sunset or midnight.)

**Night flora.** Four musical plants grow about each land region, away from
the puzzles, and glow after dark (only faintly by day):
- *Harmonic Ferns* (green / blue): big layered ferns whose fronds dip like
  piano keys. Walk through one and it plays a note of its own melody; each
  cluster has a different tune. At night a ripple runs round the keys.
- *Moonbell Mushrooms* (blue / purple): giant bell-shaped mushrooms. Walk into
  one and it chimes, and the rest of its group answers one after another.
  Their caps pulse slowly through the night, each group in step.
- *Lumen Drifters* (gold / yellow): floating, jellyfish-like plants drifting
  two or three metres up in groups around old trees. Their dangling tendrils
  sound soft tones as you pass beneath.
- *Whisper Grass* (purple / blue): tall glowing grass that whispers when the
  wind gusts through it, higher or lower with the wind's direction. Small
  glowing-eyed creatures hide in it, ducking down when you come close and
  peeking out again once you keep your distance.
(Debug: **;** teleports to each of them in turn.)

**The swamp's light, and the Mooncap Sanctuary.** The Forgotten Swamp is
dark and dusky: grey-violet fog, a brown-grey sky, tea-black water. Each
puzzle you solve brings light back to its own part of the swamp (the Drift,
the Gasworks and Rot Spire, the Whispering Fen, Mossback Lake, the Hollowcap
Grove, the Giant's Bones, the Sunken Chapel): the fog there thins, a soft
light rises, the moss freshens with flecks of spore colour, colourful
Mooncaps sprout round its edge, and the whole swamp grows a little warmer
and brighter each time ("Light returns to ..."). When the Mirelord falls the
swamp is restored as **the Mooncap Sanctuary**: a bright mushroom biome with
a pastel sky, lavender haze, teal-green moss, blossom-coloured trees,
lavender-glowing moss strands, clear turquoise water, glowing Mooncaps
everywhere (giants among the trees, never on the paths) and spores of every
colour in the air. (Debug: **I** restores the region.)

**Swamp signposts.** The Forgotten Swamp's wooden information signs are
large two-post boards with their title painted on both faces,
"~ read ~" beneath, and a lantern hung from an arm, so they show from a
distance, at dusk and through the fog. Walk up and press **E** to read the
whole text.

**The Traveler model.** The Traveler is now the Seeker
(`assets/characters/seeker/seeker.glb`): a stylized anime heroine with a high
bun in an engraved gold band, a blue hood worn down with a gold brooch, a
choker with a crystal, a white-and-blue tunic with gold trim and a teal chest
gem, a bronze pauldron on the right shoulder, a navy armband, silver-plated
bracers with teal stones, layered belts with a gold ring buckle, pouches, a
teal crystal and a tassel, a pleated blue-and-white skirt with a gold key-pattern
hem, a blue apron and a purple tabard, and tall boots with fur cuffs, crossed
straps, blue wraps and cream toe caps. She is built entirely by a Blender
script (`tools/seeker/build_seeker.py`; see `tools/seeker/README.md`), about
234,000 triangles, skinned to an armature whose bones are the animation rig's
joints, so she walks, runs, jumps, dashes, flips, blinks and plays every
instrument with the same animation as before; her scarf tail and long back
panels swing as she moves. In the character creator only Height changes her.

*Previous model (kept as a fallback if the Seeker file is missing):* the adventurer model
(`sound_garden_adventurer_1.glb`): a storybook explorer with a big head, a
high bun and ponytail, a blue scarf and tunic over a cream shirt, a glowing
pendant, a music pouch and tall boots. It was converted to
`scripts/player/adventurer_data.gd` (74 parts, turned to face forward, scaled
to about 1.65 m, arms lowered from the A-pose, smooth normals added), and each
part rides on one joint of the animation rig, so it walks, runs, jumps, dashes,
flips, blinks and plays every instrument with the same animation as before.
It keeps its own colours; in the character creator only Height changes it.
Holding the play button keeps the instrument raised.

*Earlier body (no longer used):* the traveler was a real-proportioned human
(1.72 m at average height): one smooth, solid body of about 24,000 vertices
built from a sculpted human base mesh ("Fhraze's Male Human Low-Poly Base"),
smoothed twice and skinned to the same
joints the walk, run, jump, dash and flip animations always drove, so knees,
elbows, shoulders and hips all bend in one piece. The face is drawn to
read from the game camera: large eyes with dark lash lines, a flick at the
outer corner, a dark-rimmed iris, pupil and catchlight, lids that blink, bold
two-stroke brows, a shaped nose with nostrils, and coloured lips with a dark
mouth line; seven hair styles are built to fit the skull.
Clothes are part of the body (shirt, shorts or trousers, socks and boots)
finished with a belt and buckle, collar, hems, cuffs and boot tops. While you
play, the hands find the instrument: fingers on the flute's keys at the lips,
the harp cradled on its pillar and plucked, the violin under the chin with the
bow's frog in the right hand.

**The road from the spawn** is lined with tall lamp posts in matching pairs
either side of the cobbles: stone footings, carved posts with iron bands and
an iron arm, and a glass lantern hanging over the road, lit by fireflies
drifting about inside it.

**Character creation stage.** The preview stands on a carved stone pedestal
in a meadow that rises into low hills, ringed by oaks and birches, with dense
swaying grass, daisies, bellflowers, lupines, ferns and glowing mushrooms,
soft light shafts, wandering fireflies and drifting petals.

**Grass and ground.** The grass blades are denser and smoother. They part
around you as you walk and brighten as gusts roll through. The ground has
clover patches, moss cushions, leaf litter and finer grain.

**Your traveler.** Female or Male (the female body has narrower shoulders, a
slimmer waist and fuller hips). The Explorer outfit is a short-sleeved shirt,
shorts, bare knees, socks and hiking boots; the Wanderer wears a long-sleeved
tunic and trousers tucked into tall boots. The instruments ride on the back.
Your saved look carries over.

The character is fully animated. Walking and running have separate gaits, with
the arms swinging against the legs and the body leaning and bobbing into the
stride. Jumps drive one knee up and throw the arms up. Falling brings the arms
out for balance, and landings squash and recover. **The double jump is a tucked
front flip.** Standing still, the traveler breathes, shifts weight and glances
around. After a few seconds they fidget: straightening the hat brim, stretching,
or tapping a foot. The hat, scarf, cape and long hair swing with the motion.

**Character creation.** Four tabs with a lit 3D preview (drag to turn, scroll to
zoom, "Play a Note" to see the flute pose). The camera moves in close for Face
and Hair.
- *Body:* body type (Female or Male), name, skin tone, height, build, head size
- *Face:* eye shape (Round, Almond, Gentle), eye color, eyebrows (Soft, Bold,
  Arched), markings (Cheek Stripes, Forehead Mark, Freckles) and marking color
- *Hair:* six styles (Top Knot, Short Crop, Long Ponytail, Wild Curls, Braided
  Crown, Long Flowing, Wavy Shoulder), hair color, accessory (Headband, Flower
  Crown, Feather, Explorer Hat)
- *Outfit:* outfit (Explorer or Wanderer), cloak (Scarf, Hooded Cape, Shawl),
  scarf, shirt, hat, shorts and boot colors.
  Reset brings back the explorer look.

Randomize and Reset are there too. Choices are saved between sessions.

**Settings.** Master, music and effects volume, mouse sensitivity, invert Y,
field of view, quality (Low/Medium/High), fullscreen and V-Sync, plus a
controls reference.

**The Verdant Forest.** You start with only the note **C**. Recover the other
six notes of C major, then play the whole scale at the monument under the
Great Tree to restore the forest.

The six note puzzles are medium difficulty: each needs some timing,
memory or a fight, and a mistake usually sends you back to the start of it.

| Note | Where | What you do |
|---|---|---|
| D | Bell knoll, east of the start | The buds sleep until you ring the bell. Then four C-buds spiral up a tall boulder. Each **closes again after 9 s** and only hears a C played within about 11 m, so bloom one, jump on (double jump), and bloom the next from up there |
| E | Echo Tree, across the stone bridge (west) | Listen, then echo **three rounds** of C/D phrases (4, 6, then 7 notes, each quicker). In the last round the hollow **stays dark**, so you have to tell C from D by ear. A wrong note restarts the round (needs D) |
| F | Silent Grove (north-east) | **Five** lanterns hidden in the fog, two up on rock stumps. Each glows for only **20 s**, and you can only read its note up close. Find them all, then light all five before the first goes dark |
| G | Ruins (west) | A trial in three waves: four Thornlings; then three more with two Bramble Beetles; then the **Thorn Warden**, a huge Thornling that takes two combos to break (four notes, then five). It charges and calls up its brood while you play |
| A | Waterfall pond | Cross five stepping stones: cracked ones **sink** soon after you land, mossy ones **bob** under with the swell. The stones don't recharge the wind, and the island is too high to reach without it, so keep your wind platform for the last leap |
| B | Stone spire (north-west) | Five buds spiral up the spire, D-E-F-G-A. Each opens **only if the bud just below it is open**, hears only a note played within about 8 m, and closes after 11 s. Bloom out of order and every open bud snaps shut |

**Puzzle ground.** The pond's stones and the knoll's and spire's buds don't
recharge your wind platform (only solid ground does), and if you fall in
the pond you're carried back to the shore, not to a stone.

**The stream** runs in a deeper, darker channel now, with steep banks and a
weedy bed; you can still wade it, slowly.

**Harmony** stays at 5. (The Heartbloom rewards are gone for now; extra
Harmony will be earned later in the game, in the swamps.)

**The wider forest.** The region is half again as wide as it was, with no
stone pillars on the skyline: the forest runs on to the mountains. The trees
grow tall, bare trunks with their crowns well overhead, so you can see where
you're going when you run between them. Trails
lead out from the grove, the old road, the ruins and the inn to four new
places, each with a signpost:

| Place | Where | Who lives there |
|---|---|---|
| Mosslight Hollow | far north-east, past the Silent Grove | **Hollowcaps** among giant glowing toadstools |
| Bramble Heath | far east, off the old road | **Bramble Beetles** among thorn thickets and standing stones |
| Dusk Thicket | far north-west, past the stone spire | **Gloom Moths** in a violet haze |
| Sunset Meadow | south-west, past the inn | a quiet meadow above the stream's lower reach |

Forest creatures:
- **Thornlings**: knots of bramble on root legs that scuttle after you.
- **Hollowcaps**: sulking toadstools that puff drifting spores at you (a note
  pops a spore).
- **Bramble Beetles**: great horned beetles that paw the ground and charge in
  a straight line. Dodge, and they daze themselves on trees and standing stones.
- **Gloom Moths**: big dusky moths that dart about and swoop at you.

Restoring the forest brightens the world, lights the golden staff around
the Great Tree, wakes giant flowers, clears every creature away and opens the rune
gate in the ruins. Step through it to travel to the Floating Highlands.
Once you've reached the Highlands, the main menu also offers a
**Floating Highlands** button to go straight there.

**The Floating Highlands (Region II).** Islands drift above a sea of clouds,
in G major. You arrive with all seven notes of C major, but the Highlands'
seventh note is F♯, and it has been lost: every chime and wind harp ends its
melody on a sour F, and each sour note sends a mint-green wisp drifting toward
where F♯ waits.

*The Harp.* Found on a pedestal in the Sanctum (west, over the stepping
stones). Press **V** to switch between flute and harp. Each pluck sends a
ring of sound around you that anything harp-aware within about 11 m hears.
**R** sweeps every string at once (a glissando).

| Place | Mechanic | What you do |
|---|---|---|
| Sanctum to Windward Terrace | String bridge | Pluck G then D near the anchor stone to string a bridge of light |
| Terrace to Arrival (optional) | String bridge | Pluck D, B, G for a shortcut home |
| Lift Cliffs (north-east) | Sky lifts | Pluck a note, then a higher one to raise a lift, a lower one to lower it. Reach the cliff top for **Lost String 1** |
| Cloud Walk (east) | Cloud paths | Sweep the harp at the marker posts to make the cloud road solid for a few seconds |
| Songbird Roost | Songbird flock | Beat the three Shrikes, the flock returns (**Lost String 2**), then play their song G-B-D to be carried to the Echo Spire, where **F♯** waits |
| Wind Gorge (north-west) | Wind harps | Pluck one of a wind harp's notes to turn it, then ride its stream. Climb to the high isle for **Lost String 3** |
| Lyre Lift (north edge of the Terrace) | Climbing the scale | Offer the three strings, then play the scale upward (A, B, C, D, E, F♯) to rise to the Crown |
| The Crown | Sky Lyre | Beat the last guardians, then play G A B C D E F♯ to restore the Highlands. The Lyre then turns itself into a swirling portal of all seven note colours: step in to descend to the Forgotten Swamp |

*Enemies.*
- **Discord Shrikes**: big obsidian-glass birds with hooked beaks, glowing
  crests, layered feathers and two-jointed wings. They glide in circles with
  bursts of flapping, bank into turns, watch you, and flare their wings and tail
  before folding them back to dive. Each right note of their combo knocks them
  out of a dive.
- **Squall Wisps**: sulking storm clouds by island edges that blow gusts to push
  you off. Each right note of their combo snuffs out a gust they're gathering,
  and a harp sweep stuns them.

**Aiming.** Hold **left click** to aim: the camera eases in over your
shoulder, you turn to face where you're looking, and the small circle in
the middle of the screen tightens and grows ticks. When it's over something
a note can hit, it turns red for a creature (or the note's colour for a
bell, lantern or bud) and brackets close in. A note played then flies to
that target and curves after it if it moves; a little hit marker flashes
when it lands. Each click plays a note; the zoom eases back out a moment
after you stop.

**Wind platforms** (Q or R with the flute, in mid-air): a cushion of
spinning air with a funnel of wind beneath it, ribbons of breeze and leaves
circling it. It gives a little lift as it forms, dips when you land on it,
and lasts 3 seconds. The bright band around its rim shrinks to show the time
left and flickers near the end; then it blows itself out in a puff of soft
smoke, tossing out the leaves it carried.

**The Resting Note.** The little hut where you wake in the Verdant Forest is
now a two-storey timber-framed inn: steep shingled roofs with a front cross
gable, two stone chimneys (one smoking), mullioned windows, a hanging sign and
a porch awning over a plank deck with tables, benches and barrels. Walk in
through the open front door. The taproom has a long bar with three shelves of
bottles behind it, brass taps, kegs, bar stools, round tables with stools,
mugs and candles, a crackling fireplace and lanterns hung from the beams. The
stairs on the right lead up to a corridor and three guest rooms, their doors
left open. Each room has a bed and a nightstand with a lit candle. Everything
inside is solid to walk around.

**Fighting with combos (every region).** Single notes don't hurt creatures.
Get close to one (within about 20 m) and its **combo** floats in over it
(aiming at a creature further off no longer brings it up). Your notes carry
about 26 m and then fade out, though a note sent at a puzzle reaches it
however far it is: a row of
glowing circles, one after another, each holding a note in that note's colour,
with its number key underneath. Play them in order with any instrument (number
keys, or click with the note selected). The next note spins a ring of light; a
right note bursts its circle into a bead. **A wrong note breaks the combo**:
the circles flash red and shake apart, then float back in, and you start again
from the first note. Finish the combo and the beads stream into the creature
and it breaks apart into motes of light. Combos only use notes you've found.

| Creature | Notes |
|---|---|
| Every Verdant Forest creature (Thornling, Gloom Moth, Hollowcap, Bramble Beetle), Squall Wisp, Mudling, Bloatfly, Echo Jelly, Reef Crab | 4 |
| Discord Shrike, Mire Toad | 5 |
| Bog Lurker (only while it's surfaced) | 4 |
| Thorn Warden | 2 rounds: 4 notes, then 5 |
| The Mirelord | 2 rounds: 4 notes, then 5 |

**Reading an attack.** Every creature glows a warning red-orange while it
winds up. Charges (Bramble Beetle, Thorn Warden, Bog Lurker, Reef Crab, and a
Squall Wisp's gust) draw their path on the ground first, and dives and
splashes (Gloom Moth, Discord Shrike, Bloatfly, Echo Jelly, Mudling slams and
every lobbed glob) mark the spot with a ring that fills in until it lands.
Little Thornlings crouch and glow before they spring, so step aside.

There is no taming or calming any more: every creature has to be beaten with its combo.

**The Empowered Chord.** Every creature you beat fills one of five segments of
the golden meter above the note bar. When it's full, press **X**, then play
three to five different notes (number keys or click). The chord rings out
about ¾ of a second after your last note, or at once on the fifth (press X
again to release it early). It doesn't matter which notes you pick: the game
turns them into the chord of the key that holds the most of them (a triad for
three notes, a seventh for four, a ninth for five), voiced as a rolled harp
chord over a warm pad with a shimmer on top. Five black staff lines unroll
ahead of you, rippling as they go, with your notes riding them in gold. Every
hostile creature they reach (ahead of you within about 24 m, or anywhere
within 8 m) has its combo broken at once, and a boss loses a whole round. The
meter then empties.

Falling costs one Harmony and the wind carries you back. Touch a
**wayshrine** crystal to restore Harmony and set where you'll wake.

*Music.* A G-major score (G, Em, C, D) played by pre-rendered instruments:
looping pad tones that swell from chord to chord, plucked-harp arpeggios
and a soft bass pluck on each root, over the Highlands' wind. Until you find
F♯, the D chord is sour (D-F-A) and every F♯ the harp reaches for is a dead,
muted string. Find F♯ and the music resolves; restore the Highlands and a
slow flute melody joins in. The music has its own players and the master
output has a limiter, so playing instruments never cuts it off or clips.

Restoring the Highlands warms the sky, makes every cloud path permanent, clears
away every creature and raises a rainbow, then the demo ends with a look ahead to
the Forgotten Swamp.

There's also a cracked vault wall near the ruins that the flute can't break.
It's there to hint at the Drum (Crystal Caverns).


## Region III: The Forgotten Swamp (B minor, the Violin)

Reach it through the Sky Lyre's portal at the end of the Highlands or from the
main menu once unlocked. The swamp drowns E, F♯, G and A as you arrive, and the
new note C♯ is lost there too. Only B and D still work.

**The Violin** waits on a lectern in the Sunken Chapel (east of the landing).
Hold a note to bow a beam. The beam does three things:

- It stills drifting things: logs, lily pads and gas bubbles.
- It slows time: geysers, rafts, swings and fungus shelves.
- It wears creatures down.

**R** raises a fog shield. The bow tires as you play (see the bow meter),
so let it rest. Over some deep waters the heavy air won't hold your wind platform.

The five lost notes:

| Note | Where | Puzzle |
|---|---|---|
| E | The Drift (west) | Bow-still the drifting logs before you step on them (stand on a drifting one for more than a second or so and it rolls you off). The logs have broad, flat tops, a stilled log holds for 7.5 seconds, and logs never drift into each other: one waits behind a stilled log in its lane. Ride the whirlpool's lily pads round to the gap in the islet's thorns. No Bog Lurker guards the Drift any more. |
| F♯ | Rot Spire, Gasworks (east) | Cross the crust path past the geysers. Then climb the spire's platforms on gas bubbles you freeze mid-air. |
| G | Whispering Fen (south-west) | **Listen to the Melody.** The fog is poison. At each of four stations a wisp sings you a short melody (3, 4, 4, then 5 notes), loud and clear. There's nothing to read: just listen. Play the melody back, note for note; the label over the wisp fills in a dot per right note. Get it all and the hidden stones rise to the next station; a wrong note just dims the wisp, and it sings again (it also sings again if you wait). The melodies use only notes you already hold. The swamp's sounds hush while you're in the fen, and signs at the Fen's Edge and on the first stone say "Listen to the Melody". |
| A | Mossback Lake (south-east) | Calm each giant turtle by holding its three-note melody on the violin, a full second per note, without breaking the beam. They ferry you out to the far island. |
| C♯ | The Hollowcap Grove (north-west) | **Mushroom Drums.** A shallow clearing of giant glowing mushrooms, with a stone platform holding four mushroom drums round the great golden **Crowncap**. Strike a drum (walk up and press **E**, or hit it with a note) to hear it: **Thrumcap** (deep blue, ripples the water), **Tinklecap** (small violet bell, spills spores), **Embercap** (orange, sharp wooden knock, light runs through its roots) and **Deepbell** (green, hollow tone, sets the mushrooms round it trembling). Each new drum lights its symbol on the dark tablet. Three moss stones about the grove (**I, II, III**) each drum part of the rhythm when you come near, or when you strike them. The whole rhythm is carved on the tablet beneath the symbols, six numbered beats in the drums' colours. Play it on the drums in order: **Thrumcap, Tinklecap, Deepbell, Embercap, Tinklecap, Thrumcap**. Each beat must follow within **3 seconds** (the ring round the platform shows the time left), each carved beat lights up as you play it (the next one blinks), and a wrong drum flashes them red. A third mistake, or too long a pause, starts the rhythm over. Finish it and the whole grove lights up, roots glow under the water, the Crowncap opens and C♯ rises from its heart. |

There is also an optional **Heartbloom** on the Giant's Bones, behind **the
Giant's Chimes**. Five vertebrae hang on sinew from the giant's spine and swing
along it, each at its own pace. Step in between the ribs and bow a chime with the
violin: time slows around it. Let the beam go and it holds still exactly where it
is. Held straight down over its glowing ring in the mud, it rings true (gold) for
14 seconds; held crooked, it rings sour (red) and shakes loose after a second.
Get all five ringing true at once and the heart blooms on top of the spine. Climb
up for +1 Harmony for good.

Mirewatch, where the swamp's ways meet, is now just its round deck on stilts
(the little huts around it are gone).

**The finale:** play B C♯ D E F♯ G A, rising, at the Drowned Gate (north). Beyond
it, the **Mirelord** rises in the Heart of the Mire. It is a hill of living mud
with these attacks:

- **Mud volleys** that leave sticky puddles.
- **Leap and slam** with a shockwave you must jump over (the stone pillars help).
- **Mud waves** once it's hurt.
- **At half health** it tears three Mudlings from its body and fights on enraged.

It takes two combos (four notes, then five): the first tears away half of its
mud and makes it split. Its stuck fists after a slam are the safest moment
to play. Beat it to claim a second Heartbloom and restore the swamp.

## Region IV: The Ocean of Echoes (A major)

Reach it from the Swamp's end card ("Dive into the Ocean") or from the main
menu once unlocked. The whole region is underwater: you sink slowly, Space
gives up to three swim strokes before you touch the floor again, and you
trail bubbles. Glowing cyan, soft lavender and pearl-white stone, with warm
gold light from the ancient ruins. The echoes have scattered C♯, D, E and F♯,
and the new note **G♯** is lost too. Only A and B still work.

**The Sunken Kingdom (centre).** The palace stands on a plateau ringed by a
deep rift. Play the tablet's phrase (A B A) at the broken south bridge and it
lifts back into an arch. Around it are districts of drowned houses with
glowing windows, towers, an eastern castle and a plaza with a fountain.

The five lost notes:

| Note | Where | Puzzle |
|---|---|---|
| E | Luminous Coral Gardens (east) | Giant flowers open to the phrases on their buds and become platforms spiralling up the great coral tree to a shelf. |
| D | Kelp Shoals (west) | Wake three ancient wind chimes with their phrases. Each sends a current you can ride. When all three currents meet, the sand drift blows apart and opens a hidden grotto. |
| F♯ | Ship Graveyard (north-west) | Three siren shells around the wrecks each sing a two-note fragment. Put the whole song together (A B E A D B) and play it at the galleon's bell. The treasure-room hatch falls open (a Heartbloom waits inside too). |
| C♯ | Singing Caverns (north-east) | Each memory crystal (I to IV) sings one note when you come near. Inside the caverns your notes echo back. Play the four in order at the crystal cage. |
| G♯ | Hall of Forgotten Melodies (north of the palace) | Three statues each hold an instrument and wait for one note (C♯, F♯, E). When all three sing, the north bridge rises and the Hall's door sinks into the floor. |

**Hidden rewards:** 12 pearl clams open when you play a note nearby. Collect
all 12 Moon Pearls for a Heartbloom. Look for the graveyard's hidden cave and
the pearl on top of the cavern's crystal pillar too. Echo Jellies (four-note
combos, they sting on touch) and Reef Crabs (four-note combos, they rush and
pinch) guard the reaches.

**The finale:** with all seven notes, play A B C♯ D E F♯ G♯ at the Tide Organ
in the palace. The sea brightens, the whales answer, and the kingdom's windows
light up.

## Sharing it with friends

Send them **Sound Garden (for friends).zip**. They unzip it and double-click
**Play Sound Garden**. The launcher (`game/launcher/launch.ps1`):

1. Finds Godot 4 on their PC (Desktop, Downloads, Documents, Program Files,
   Steam, Scoop, WinGet...). If it can't, it asks them to pick their Godot
   program once and remembers it.
2. The first time, prepares the game files (`godot --headless --import`, up
   to a minute).
3. Puts a **Sound Garden** shortcut with the game's icon on their desktop
   that starts the game straight in Godot, with no console window.
4. Starts the game with `-- --play`, which turns off the testing shortcuts
   and the "every region open" menu, so it plays like a finished game.

They need Godot 4.3 or newer (made and tested with 4.7.2).

**Standalone Windows version (no Godot needed):** `_export/Sound Garden.exe`
(about 111 MB, everything packed inside). Send that one file and they
double-click it. Windows SmartScreen may warn that it's from an unknown
publisher because it isn't code-signed: click **More info → Run anyway**.
To rebuild it after changes: Project → Export → Windows Desktop → Export
Project, with "Export With Debug" unticked.

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | W A S D | Left stick |
| Look | Mouse | Right stick |
| Sprint | Shift | |
| Jump | Space | A |
| Double jump (Ocean: up to three swim strokes) | Space again in mid-air | A |
| Dash (one in mid-air) | C / Ctrl | Right stick click |
| Play the selected note | Left click / F | X |
| Empowered Chord (when the meter is full), then 3-5 notes | X | Left stick click |
| Play the notes of the region's scale (Classic) · finger holes (Fingerings, see below) | 1 to 7 (C-B in the forest, G-F♯ in the Highlands, B-A in the swamp, A-G♯ in the ocean) | |
| Choose a note | Mouse wheel | LB / RB |
| Switch flute / harp / violin | V | D-pad up |
| Target the next enemy (lock on; press again to cycle) | Tab | D-pad right |
| Zoom in over the shoulder (hold; playing never zooms on its own) | Right click (hold) | |
| Violin: bow (hold, sweep the mouse) · fog shield | Left click (hold) · R | |
| Flute: wind platform (in mid-air) · Harp: sweep | R | B |
| Wind platform (in mid-air) | Q | D-pad down |
| Interact / listen / read | E | Y |
| Pause | Esc / P | Start |
| Change any of these keys | Settings → Key Bindings | |
| Toggle help panel | H | |
| Open the map | M | Back |
| Minimap on/off | Settings | |
| Show frame rate | F3 | |

### Playing technique (Settings → Playing)

Playing an instrument is a skill, not just a key press. Each part can be turned down or off in **Settings → Playing**, and **Notes: Classic (1-7)** with **Tuning: Off**, **Rhythm: Off** and **Bow & pluck with mouse** unticked plays exactly as before. A gamepad always plays the selected note directly.

| Setting | What it does |
|---|---|
| **Notes: Fingerings (1-4 + click)** (default) | Keys 1-4 are four finger holes. Hold a shape, then click (or F) to play. The low notes take more fingers: root `1+2+3+4`, 2nd `1+2+3`, 3rd `1+2`, 4th `1`; the upper notes are the same shapes with finger 1 lifted: 5th `2+3+4`, 6th `2+3`, 7th `2`. The note bar and each enemy's combo show the shapes. |
| **Tuning: Easy / Normal / Hard** (every instrument) | Each note starts slightly flat or sharp. Move the mouse up (sharper) or down (flatter) and watch the pitch gauge beside the note bar (the one the trumpet uses): the chevrons light when you're sharp or flat, and the middle dot lights and reads IN TUNE when you're there. **Flute & trumpet:** hold play, tune, let go; out of tune, or out of breath (about 2.6 s), the note cracks. **Harp:** tune, then flick to pluck (or let go, with mouse plucking off); a flick out of tune buzzes. **Violin:** tune while you bow; the note and beam only reach anything once it's in tune. Boss fights narrow the in-tune zone. Wind and harp notes hold a faint tone so you can also tune by ear. On the trumpet, the gauge shows the wheel's LOW / MIDDLE / HIGH when you're not tuning. |
| **Rhythm: On-beat bonus / Strict** | Every combo pulses on a beat: a ring closes on the next note and a soft tick marks the beat. Notes on the beat get PERFECT or GOOD. Every 6 on-beat notes in a row add a point of Empowered Chord charge, and a whole combo on the beat charges it twice. With Strict, an off-beat note breaks the combo. |
| **Bow & pluck with mouse** | Violin: hold click and sweep the mouse left and right to bow. Faster is louder, the beam only works while the bow moves, and the bow has to turn round at each end. Changing the fingering mid-stroke changes the note. Harp: choose the note, then flick the mouse sideways to pluck it within 0.7 s; a sharper flick is louder. |

### Testing shortcuts (only when run from the Godot editor)

| Key | Does |
|---|---|
| T | Teleport to the next landmark in the current region (the forest's last two are the inn's taproom and upstairs) |
| N (Swamp) | Grant the violin and every note of B minor |
| N (Ocean) | Grant every note of A major |
| N | Also fills the Empowered Chord meter. Forest: grant all seven notes. Highlands: grant the Harp, F♯ and the three Lost Strings |
| K | Highlands: clear every creature. Forest and Swamp: finish one combo round on every creature within 40 m (and the boss) |
| J | Autopilot: walk sideways, then run, then off (for watching the animations) |
| O | Slow motion on/off |
| Y | Line up one of each creature in front of you, frozen, to look at (Forest: all four kinds plus the Thorn Warden; Highlands: a Shrike and a Squall). Press again to clear them away, again to clear |
| U | Ocean: solve every puzzle at once (bridge, chimes, statues, the bell song, the echo cage, the flowers) and print the results. Swamp: walk the fen riddle, play the Hollowcap rhythm (one wrong beat, then the right six), calm the mossbacks, play the gate's scale and print the results. Forest: run a self-test of the note puzzles' rules (sleeping and wilting buds, the spire's order, the grove lanterns, the Echo Tree's phrases, the pond stones) and print the results to the Output panel |

These are switched off automatically in exported builds, and in the shared
copy started with **Play Sound Garden** (it runs the game with `-- --play`).

## How it's built

There are no imported models, textures or audio files. Everything is
generated when the game starts:

- **Terrain, water, the Great Tree, ruins, the inn and all foliage** are built
  from code in `scripts/world/forest.gd` and `scripts/world/mesh_lib.gd`.
- **The Floating Highlands** (islands, the cloud sea, the far archipelago,
  ruins and every puzzle) are built in `scripts/world/highlands.gd`.
- **The harp** is a Karplus-Strong plucked-string synth, tuned per region.
- **Every sound** (flute notes, the bell, creatures, the waterfall) is
  synthesized in `scripts/autoload/audio.gd`. The ambient music is generated
  live and changes mood: quieter and slightly out of tune while the forest is
  broken, then richer once it's restored.
- **Shaders** for terrain, foliage, grass, water, waterfalls, clouds and runes
  are in `shaders/`.

### Graphics

- **Flora** (`scripts/world/flora.gd`): a leaf atlas painted in code (broad
  leaves, fir needles, blossom sprays, willow strands; cached in
  `user://cache`), branching trees grown from a species table (oak, birch,
  pine, blossom, willow, cypress, shrubs), and a catalogue of ground plants:
  grass tufts, meadow grass, clover, daisies, bellflowers, lupines, tulips,
  reeds and cattails, lily pads and ferns. The glowing plants are glow-caps,
  glowbulbs, lantern flowers and spore puffs. Trees have near and far meshes
  and are planted in distance-culled chunks; grass density and draw distance
  follow the Quality setting.
- **Water** (`shaders/water.gdshader`): refracts what lies beneath and tints
  it by depth (red light fades first, so deep water turns green-teal), with
  caustics on the bed, fresnel reflections (screen-space for the banks,
  trees and rocks, the sky beyond), layered rippling, a baked flow map that
  carries the ripples down the stream and out from the waterfalls, and foam
  at the shoreline and in fast water. Waterfalls
  (`shaders/waterfall.gdshader`) fall in an arc off the plateau lip as two
  layered sheets of racing streaks that break into white water, with ragged
  edges and churning foam rings where they land.
- **The stone bridge** to the Echo Tree is an arched footbridge: a ring of
  wedge stones with a keystone, coursed masonry spandrels and arch barrel, a
  projecting cornice, a flagstone deck that follows the curve, parapets with
  capstones, end posts with ball finials, trailing ivy, and ferns and
  boulders at the banks.
- **Surfaces**: bark (furrows, plates, birch marks, moss), leaf cards with
  wind and back-lighting, a terrain shader with cobbled roads, ruin
  flagstones, pebbled dirt trails, wet shorelines and layered cliffs, stone
  with masonry, marble veins and column flutes, wood grain and planks, and
  marble plaza paving on the islands. All are bump-lit from procedural
  height (`shaders/surface.gdshaderinc`).
- **Hero trees and distant forest**: the Great Tree and the Songbird Roost
  tree are grown by the same generator (with giant species tables); every
  distant crown (the far forest, spire summits, far islands) is built from
  leaf-card clusters instead of blobs.
- **Effects** (`scripts/gameplay/fx.gd`, `shaders/sound_wave.gdshader`):
  harp plucks send a single faint ripple across the ground (no particles);
  a flute note leaves the flute through a little ring of light, flies as a
  beating, haloed glyph with two motes spiralling round it that draw a
  twisting double ribbon behind it (`note_trail.gd`), and lands with a
  ringing shock ring on a target or a soft fizzle against the world; wind
  platforms vanish in billowing smoke; healing the Songbird Roost sets swirling motes, a light
  column, golden notes and drifting blossom around the tree.
- **Sky** (`shaders/sky.gdshader`): gradient, sun disc and halo, drifting
  sun-lit cumulus and cirrus, tuned per region.
- **Character** (`scripts/player/character_model.gd`,
  `shaders/character/`): skin with subsurface scattering, woven cloth, grained
  leather, strand-clump hair, eyes with a striated iris and wet cornea, hands
  with fingers, and clothing detail (collar, rimmed buttons, framed buckle,
  pouches, stitched satchel, laced bracers and boots).

```
scenes/main.tscn            entry scene (one node; everything else is built in code)
scripts/main.gd             game flow: loading, menu, camera fall, pause, respawn, ending
scripts/autoload/           GameState (settings, character, notes, input map), Audio
scripts/world/              forest and Highlands generators, mesh/material helpers
scripts/player/             player controller and the procedural character model
scripts/gameplay/           notes, flowers, bell, Echo Tree, lanterns, pond stones, monument, gate, and the forest
                            creatures (Thornlings, Hollowcaps, Bramble Beetles, Gloom Moths, built on
                            forest_creature.gd and modelled with creature_kit.gd)
scripts/gameplay/highlands/ harp, anchor stones, string bridges, sky lifts, cloud paths, wind harps,
                            songbirds, lost strings, wayshrines, Sky Lyre, Shrikes, Squalls
scripts/ui/                 theme, main menu, character creator, settings, pause, HUD
shaders/                    all visual shaders
fonts/                      Cardo (SIL Open Font License)
```

### Tuning tips

- Layout constants (positions of the pond, ruins, grove and so on) are at the
  top of `forest.gd`.
- Movement feel: `WALK_SPEED`, `SPRINT_SPEED`, `JUMP_VELOCITY` and `GRAVITY`
  in `player.gd`.
- Echo Tree rounds (length, speed, lit or dark): `ROUNDS` in `echo_tree.gd`.
- Puzzle timings: `wilt_time` / `hear_range` on the knoll and spire buds and
  `lit_time` on the grove lanterns (all set in `_build_gameplay` in
  `forest.gd`); stone kinds and heights in `stone_specs`; the Warden's
  health and size at the top of `thornling.gd`.
- Which notes the spire flowers need: `notes_needed` in `forest.gd`.

### Swapping to Option B (modes) later

Per the design spreadsheet, ownership of notes (`GameState.notes_found`) is
kept separate from which scale a region uses, so the progression system can
change without rebuilding the level.

## Credits

- Human base mesh: "Male Human Low-Poly Base" by Fhraze (converted and reshaped for the game).

Fonts: Cardo by David Perry, SIL Open Font License (see `fonts/OFL-Cardo.txt`).
