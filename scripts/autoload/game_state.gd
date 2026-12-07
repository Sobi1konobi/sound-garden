extends Node
## Global game state: settings, character appearance, collected notes,
## the player's Harmony (health) and the input map.

signal notes_changed
signal harmony_changed(value: int, max_value: int)
signal settings_changed
signal character_changed
signal message(text: String, duration: float)
signal region_restored
signal objectives_changed
signal instrument_changed(instrument: String)
@warning_ignore("unused_signal")
signal note_played(index: int, pos: Vector3)
## A flute note struck something that listens for notes (for the crosshair's hit marker).
@warning_ignore("unused_signal")
signal note_landed(pos: Vector3, on_creature: bool)
@warning_ignore("unused_signal")
signal harp_played(index: int, pos: Vector3, sweep: bool)
## The Empowered Chord's charge: one point for each creature you calm.
signal empower_changed(value: int, max_value: int)
## The trumpet's pitch changed (-1 low, 0 middle, 1 high).
signal pitch_changed(pitch: int)

## Note indices: 0-6 are the naturals C D E F G A B, 7 is F sharp
## (the first lost sharp, found in the Floating Highlands), 8 is C sharp
## (lost in the Forgotten Swamp) and 9 is G sharp (lost in the Ocean of Echoes).
const NOTE_NAMES: Array[String] = ["C", "D", "E", "F", "G", "A", "B", "F\u266f", "C\u266f", "G\u266f"]
const NOTE_FREQS: Array[float] = [523.25, 587.33, 659.25, 698.46, 783.99, 880.0, 987.77, 739.99, 554.37, 830.61]
const NOTE_COLORS: Array[Color] = [
	Color(1.00, 0.36, 0.36), # C - red
	Color(1.00, 0.62, 0.28), # D - orange
	Color(1.00, 0.88, 0.32), # E - yellow
	Color(0.45, 0.95, 0.45), # F - green
	Color(0.35, 0.85, 1.00), # G - sky
	Color(0.48, 0.55, 1.00), # A - indigo
	Color(0.85, 0.50, 1.00), # B - violet
	Color(0.40, 1.00, 0.82), # F sharp - mint
	Color(1.00, 0.42, 0.72), # C sharp - rose
	Color(1.00, 0.93, 0.78), # G sharp - pearl
]
const NOTE_COUNT := 10
## Semitone of each note above C (for telling minor from major thirds).
const NOTE_SEMITONES: Array[int] = [0, 2, 4, 5, 7, 9, 11, 6, 1, 8]

## Regions: 0 Verdant Forest (C major), 1 Floating Highlands (G major),
## 2 Forgotten Swamp (B minor), 3 Ocean of Echoes (A major).
const REGION_NAMES: Array[String] = ["The Verdant Forest", "The Floating Highlands", "The Forgotten Swamp", "The Ocean of Echoes"]
const REGION_SCALES := [[0, 1, 2, 3, 4, 5, 6], [4, 5, 6, 0, 1, 2, 7], [6, 8, 1, 2, 7, 4, 5], [5, 6, 8, 1, 2, 7, 9]]
const REGION_KEYS: Array[String] = ["C major", "G major", "B minor", "A major"]
## Notes the ocean's echoes scatter when you arrive (one waits in each of its
## five reaches; G sharp is the new lost note).
const OCEAN_SCATTERED := [8, 1, 2, 7]   # C sharp, D, E, F sharp
## Notes the swamp drowns when you arrive (you win them back one by one).
const SWAMP_DROWNED := [2, 7, 4, 5]     # E, F sharp, G, A
## Heartblooms of the swamp: each one found raises Harmony by one, for good.
const HEARTS := ["heart_swamp_ribs", "heart_swamp_mire", "heart_ocean_ship", "heart_ocean_pearls"]
const PROGRESS_PATH := "user://progress.cfg"

const SETTINGS_PATH := "user://settings.cfg"
const CHARACTER_PATH := "user://character.cfg"
const KEYBIND_PATH := "user://keybinds.cfg"
## The actions the player can rebind in Settings, with their names there.
const REBINDABLE := [
	["move_forward", "Move forward"],
	["move_back", "Move back"],
	["move_left", "Move left"],
	["move_right", "Move right"],
	["jump", "Jump / swim"],
	["sprint", "Sprint"],
	["dash", "Dash"],
	["play_note", "Play the selected note"],
	["aim_zoom", "Zoom in (hold)"],
	["alt_play", "Flute: wind  ·  Harp: sweep  ·  Violin: shield"],
	["note_prev", "Previous note"],
	["note_next", "Next note"],
	["wind_platform", "Wind platform"],
	["switch_instrument", "Switch instrument"],
	["target_enemy", "Target the next enemy"],
	["interact", "Interact / listen"],
	["toggle_map", "Map"],
	["note_1", "Note 1"],
	["note_2", "Note 2"],
	["note_3", "Note 3"],
	["note_4", "Note 4"],
	["note_5", "Note 5"],
	["note_6", "Note 6"],
	["note_7", "Note 7"],
	["empowered_chord", "Empowered Chord"],
]
var _default_binds: Dictionary = {}

const MAX_HARMONY := 5           # Harmony stays at five in the forest and the Highlands

var notes_found: Array[bool] = [true, false, false, false, false, false, false, false, false, false]
var harmony: int = MAX_HARMONY
const EMPOWER_MAX := 5
var empower: int = 0
var restored: bool = false
## Time of day, 0..1 (0 = midnight, 0.25 = sunrise, 0.5 = noon, 0.75 = sunset).
## Kept with the save; scripts/world/day_night.gd moves it on.
var time_of_day := 0.3
var in_game: bool = false
var region := 0
var pending_region := 0          # the region main.gd builds on its next load
var has_harp := false
var has_violin := false
var has_trumpet := false
## The trumpet plays each note low, middle or high (an octave apart):
## -1, 0 or 1. The mouse wheel moves it.
var trumpet_pitch := 0
## The pitch of the note being played or landing right now: the trumpet's
## pitch for a trumpet note, 0 for any other instrument. Puzzles and
## creatures that care about pitch read this while they hear a note.
var played_pitch := 0
var played_on_trumpet := false
const PITCH_NAMES := {-1: "LOW", 0: "MIDDLE", 1: "HIGH"}
var strings_found := 0           # Lost Strings of the Sky Lyre (Highlands)
var instrument := "flute"        # "flute" | "harp" | "violin"
var boss_defeated := false
var pearls := 0              # Moon Pearls found in the Ocean of Echoes (this run)
var intro_shown := false   # the studio ident plays once per launch

## Saved between sessions: which regions have been reached and restored.
var progress := {
	"forest_restored": false,
	"highlands_unlocked": false,
	"highlands_restored": false,
	"swamp_unlocked": false,
	"swamp_restored": false,
	"heart_swamp_ribs": false,
	"heart_swamp_mire": false,
	"ocean_unlocked": false,
	"ocean_restored": false,
	"heart_ocean_ship": false,
	"heart_ocean_pearls": false,
}

var settings := {
	"master_volume": 0.85,
	"music_volume": 0.7,
	"sfx_volume": 0.9,
	"mouse_sensitivity": 0.25,
	"invert_y": false,
	"fov": 70.0,
	"fullscreen": true,
	"window_mode": 1,   # 0 windowed, 1 fullscreen (borderless), 2 exclusive fullscreen
	"resolution": "",   # "WxH"; empty = the screen's own
	"vsync": true,
	"quality": 2, # 0 low, 1 medium, 2 high
	"minimap": true,
	# how instruments are played (see the "Playing" section in Settings)
	"play_style": 1,      # 0 classic (1-7 play the notes), 1 fingerings (hold 1-4, then click to blow)
	"tuning": 2,          # flute & trumpet: 0 off, 1 easy, 2 normal, 3 hard (hold the note, tune it with the mouse)
	"rhythm": 1,          # combat: 0 off, 1 on-beat bonus, 2 strict (off-beat notes break the combo)
	"string_strokes": true,   # violin: move the mouse to bow  ·  harp: flick the mouse to pluck
}

const SKIN_TONES: Array[Color] = [
	Color(0.965, 0.843, 0.765), Color(0.918, 0.753, 0.620), Color(0.827, 0.624, 0.471),
	Color(0.690, 0.471, 0.314), Color(0.541, 0.353, 0.231), Color(0.369, 0.231, 0.149),
]
const HAIR_COLORS: Array[Color] = [
	Color(0.114, 0.102, 0.122), Color(0.290, 0.184, 0.133), Color(0.478, 0.290, 0.165), Color(0.647, 0.282, 0.165),
	Color(0.851, 0.698, 0.416), Color(0.788, 0.776, 0.761), Color(0.184, 0.435, 0.451), Color(0.420, 0.247, 0.541),
]
const EYE_COLORS: Array[Color] = [
	Color(0.231, 0.165, 0.114), Color(0.353, 0.478, 0.227), Color(0.227, 0.416, 0.604),
	Color(0.478, 0.353, 0.165), Color(0.290, 0.627, 0.627), Color(0.541, 0.290, 0.690),
]
const CLOTH_COLORS: Array[Color] = [
	Color(0.184, 0.498, 0.525), Color(0.239, 0.420, 0.278), Color(0.541, 0.231, 0.231), Color(0.757, 0.541, 0.227),
	Color(0.294, 0.310, 0.561), Color(0.431, 0.294, 0.545), Color(0.847, 0.824, 0.753), Color(0.227, 0.227, 0.251),
	Color(0.38, 0.42, 0.17), Color(0.27, 0.46, 0.17), Color(0.54, 0.55, 0.31),
]
const HAIR_STYLES: Array[String] = ["Top Knot", "Short Crop", "Long Ponytail", "Wild Curls", "Braided Crown", "Long Flowing", "Wavy Shoulder"]
const BODY_TYPES: Array[String] = ["Female", "Male"]
const EYE_SHAPES: Array[String] = ["Round", "Almond", "Gentle"]
const BROW_STYLES: Array[String] = ["Soft", "Bold", "Arched"]
const MARKINGS: Array[String] = ["None", "Cheek Stripes", "Forehead Mark", "Freckles"]
const ACCESSORIES: Array[String] = ["None", "Headband", "Flower Crown", "Feather", "Explorer Hat"]
const OUTFITS: Array[String] = ["Explorer", "Wanderer"]
const TAILS: Array[String] = ["Fox Tail", "None"]
## The Explorer look every new journey starts with.
const EXPLORER_LOOK := {
	"body_type": 0, "skin": 1, "hair_style": 6, "hair_color": 3, "eye_color": 1,
	"scarf_color": 9, "tunic_color": 10, "hat_color": 8, "height": 0.96, "build": 0.5,
	"head_size": 1.24, "eye_shape": 0, "brow_style": 0, "marking": 3, "marking_color": 3,
	"accessory": 4, "cloak": 0, "pants_color": 2, "boots_color": 0, "outfit": 0, "tail": 0,
}
const STYLE_VERSION := 2
const CLOAKS: Array[String] = ["Scarf", "Hooded Cape", "Shawl"]
const LEATHER_COLORS: Array[Color] = [
	Color(0.40, 0.26, 0.16), Color(0.26, 0.17, 0.11), Color(0.55, 0.38, 0.22),
	Color(0.30, 0.29, 0.33), Color(0.20, 0.22, 0.26), Color(0.45, 0.42, 0.36),
]
const MARKING_COLORS: Array[Color] = [
	Color(0.35, 0.85, 1.00), Color(0.96, 0.79, 0.44), Color(0.85, 0.30, 0.30),
	Color(0.95, 0.95, 0.92), Color(0.55, 0.40, 0.85),
]

var character := {
	"name": "Traveler",
	"body_type": 0,
	"skin": 1,
	"hair_style": 6,
	"hair_color": 3,
	"eye_color": 1,
	"scarf_color": 9,
	"tunic_color": 10,
	"hat_color": 8,
	"height": 0.96,
	"build": 0.5,
	"head_size": 1.24,
	"eye_shape": 0,
	"brow_style": 0,
	"marking": 3,
	"marking_color": 3,
	"accessory": 4,
	"cloak": 0,
	"pants_color": 2,
	"boots_color": 0,
	"outfit": 0,
	"tail": 0,
	"style_version": 2,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()
	_snapshot_default_binds()
	_load_keybinds()
	_load_settings()
	_load_character()
	_load_progress()
	apply_settings()


# ---------------------------------------------------------------- notes

func has_note(i: int) -> bool:
	return i >= 0 and i < NOTE_COUNT and notes_found[i]


# ---------------------------------------------------------------- playing technique

## Fingerings: which of the four finger holes (the note_1..note_4 keys,
## 1-4 by default) are covered for each degree of the scale. The low
## register keeps the first finger down and lifts from the bottom; the upper
## register is the same shapes with the first finger lifted. The root takes
## all four fingers, so low notes are the hardest to grab quickly.
const FINGERINGS: Array[int] = [
	0b1111,   # 1st degree   1 2 3 4
	0b0111,   # 2nd          1 2 3
	0b0011,   # 3rd          1 2
	0b0001,   # 4th          1
	0b1110,   # 5th            2 3 4
	0b0110,   # 6th            2 3
	0b0010,   # 7th            2
]
const HOLES := 4

## True when notes are chosen by fingering (hold holes, then blow / bow / pluck).
func fingering_mode() -> bool:
	return int(settings.get("play_style", 1)) == 1


## The holes being covered right now, as a bit mask (bit k = note_{k+1}).
func held_holes() -> int:
	var m := 0
	for k in HOLES:
		if Input.is_action_pressed("note_%d" % (k + 1)):
			m |= 1 << k
	return m


## The scale degree (0-6) a hole mask fingers, or -1 for no fingering.
func degree_for_holes(mask: int) -> int:
	return FINGERINGS.find(mask)


## The note (0-9) the held fingering plays in this region's scale, or -1.
func fingered_note() -> int:
	var d := degree_for_holes(held_holes())
	return -1 if d < 0 else int(scale()[d])


## How strict the flute & trumpet tuning is: [start offset min, max, in-tune
## zone, wobble] in semitones. Empty when tuning is off.
func tuning_params() -> Array:
	match int(settings.get("tuning", 2)):
		1: return [0.3, 0.6, 0.24, 0.03]
		2: return [0.4, 0.9, 0.15, 0.05]
		3: return [0.55, 1.2, 0.09, 0.08]
	return []


func rhythm_mode() -> int:
	return int(settings.get("rhythm", 1))


## On-beat notes in a row (any creature). Every RHYTHM_STREAK_STEP of them
## adds a point of Empowered Chord charge.
var rhythm_streak := 0
const RHYTHM_STREAK_STEP := 6
## The last timing judgement, for the HUD: 2 perfect, 1 good, 0 off beat.
signal rhythm_judged(grade: int, pos: Vector3)


## The seven notes of the current region's scale, in scale order.
## A creature was calmed: the Empowered Chord charges by one.
func add_empower(n: int = 1) -> void:
	var was := empower
	empower = clampi(empower + n, 0, EMPOWER_MAX)
	if empower != was:
		empower_changed.emit(empower, EMPOWER_MAX)
		if empower == EMPOWER_MAX and was < EMPOWER_MAX:
			var key := binding_text("empowered_chord")
			show_message("The Empowered Chord is charged!\nPress %s, then play 3 to 5 notes." % key, 5.0)


func empower_full() -> bool:
	return empower >= EMPOWER_MAX


## Spends the full charge on a chord.
func use_empower() -> void:
	empower = 0
	empower_changed.emit(empower, EMPOWER_MAX)


func scale() -> Array:
	return REGION_SCALES[region]


func scale_name() -> String:
	return REGION_KEYS[region]


## Position of a note in the current scale (0-6), or -1 if not in it.
func scale_degree(i: int) -> int:
	return scale().find(i)


## Rank of a note by pitch in the current region (used by sky lifts).
## F natural sits just below F sharp in the Highlands.
func pitch_rank(i: int) -> float:
	var d := scale_degree(i)
	if d >= 0:
		return float(d)
	if region == 1 and i == 3:
		return 5.5
	if region == 2 and i == 0:
		return 0.5
	if region == 3 and i == 4:
		return 5.5
	return float(i)


## How many notes of the current region's scale have been found.
func found_count() -> int:
	var n := 0
	for i in scale():
		if notes_found[i]:
			n += 1
	return n


func collect_note(i: int) -> void:
	if i < 0 or i >= NOTE_COUNT or notes_found[i]:
		return
	notes_found[i] = true
	notes_changed.emit()
	objectives_changed.emit()
	if region == 1:
		if i == 7:
			show_message("The lost note F\u266f is yours!\nIts bright voice resolves every sour song in the sky.", 7.0)
		return
	if region == 3:
		if found_count() == 7:
			show_message("Every note of A major sings again!\nSwim to the Palace at the heart of the Sunken Kingdom and play A B C\u266f D E F\u266f G\u266f at the Tide Organ.", 8.0)
		elif i == 9:
			show_message("The lost note G\u266f is yours!   (%d / 7)\nIt shines like a pearl in the dark water." % found_count(), 6.0)
		else:
			show_message("Echoing note recovered: %s   (%d / 7)" % [NOTE_NAMES[i], found_count()], 4.0)
		return
	if region == 2:
		if found_count() == 7:
			show_message("Every note of B minor sounds again!\nThe Drowned Gate in the far north can open now: play the scale B C\u266f D E F\u266f G A before it.", 8.0)
		elif i == 8:
			show_message("The lost note C\u266f is yours!   (%d / 7)\nThe frogs' sour croaking falls quiet." % found_count(), 6.0)
		else:
			show_message("Drowned note recovered: %s   (%d / 7)" % [NOTE_NAMES[i], found_count()], 4.0)
		return
	if found_count() == 7:
		show_message("All seven notes of C major recovered!\nPlay the full scale C-D-E-F-G-A-B at the monument beneath the Great Tree.", 7.0)
	else:
		show_message("Lost note recovered: %s   (%d / 7)" % [NOTE_NAMES[i], found_count()], 4.0)


## Starts a fresh run in a region. Arriving in the Highlands, the traveler
## already carries all seven notes of C major from the forest.
func reset_run(for_region: int = 0) -> void:
	region = for_region
	notes_found = [true, false, false, false, false, false, false, false, false, false]
	if region >= 1:
		for i in 7:
			notes_found[i] = true
	if region >= 2:
		# the traveler carries F sharp and the harp from the Highlands...
		notes_found[7] = true
		# ...but the swamp drowns four of the notes as soon as they arrive
		for i in SWAMP_DROWNED:
			notes_found[i] = false
	if region >= 3:
		# the swamp's notes all came home, C sharp with them...
		for i in [6, 8, 1, 2, 7, 4, 5]:
			notes_found[i] = true
		notes_found[0] = false
		notes_found[3] = false
		notes_found[4] = false
		# ...but the sea's echoes scatter four of them as soon as you dive in
		for i in OCEAN_SCATTERED:
			notes_found[i] = false
	harmony = max_harmony()
	restored = false
	in_game = false
	has_harp = region >= 2
	has_violin = region >= 3
	has_trumpet = region >= 4
	trumpet_pitch = 0
	pearls = 0
	strings_found = 0
	instrument = "flute"
	boss_defeated = false


func collect_harp() -> void:
	has_harp = true
	objectives_changed.emit()
	notes_changed.emit()


func collect_string() -> void:
	strings_found += 1
	objectives_changed.emit()


func collect_violin() -> void:
	has_violin = true
	objectives_changed.emit()
	notes_changed.emit()


func collect_trumpet() -> void:
	has_trumpet = true
	objectives_changed.emit()
	notes_changed.emit()


func set_trumpet_pitch(p: int) -> void:
	p = clampi(p, -1, 1)
	if p == trumpet_pitch:
		return
	trumpet_pitch = p
	pitch_changed.emit(p)


## True if the note being heard right now was played on the trumpet at pitch `p`.
func heard_pitch(p: int) -> bool:
	return played_on_trumpet and played_pitch == p


## The instruments carried, in the order Tab steps through them.
func instruments() -> Array[String]:
	var out: Array[String] = ["flute"]
	if has_harp:
		out.append("harp")
	if has_violin:
		out.append("violin")
	if has_trumpet:
		out.append("trumpet")
	return out


func set_instrument(which: String) -> void:
	if which == "harp" and not has_harp:
		return
	if which == "violin" and not has_violin:
		return
	if which == "trumpet" and not has_trumpet:
		return
	if instrument == which:
		return
	instrument = which
	instrument_changed.emit(which)


# ---------------------------------------------------------------- progress (saved)

func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS_PATH) != OK:
		return
	for key in progress.keys():
		progress[key] = cfg.get_value("progress", key, progress[key])
	time_of_day = float(cfg.get_value("world", "time_of_day", time_of_day))


func save_progress() -> void:
	var cfg := ConfigFile.new()
	for key in progress.keys():
		cfg.set_value("progress", key, progress[key])
	cfg.set_value("world", "time_of_day", time_of_day)
	cfg.save(PROGRESS_PATH)


func unlock(key: String) -> void:
	if progress.get(key, false) == true:
		return
	progress[key] = true
	save_progress()


# ---------------------------------------------------------------- harmony (health)

## Five, plus one for every Heartbloom found in the swamp (kept for good).
func max_harmony() -> int:
	return MAX_HARMONY + hearts_found()


func hearts_found() -> int:
	var n := 0
	for k in HEARTS:
		if progress.get(k, false) == true:
			n += 1
	return n


## Takes a Heartbloom: Harmony grows by one for good, and refills.
func claim_heart(key: String) -> void:
	if progress.get(key, false) == true:
		return
	unlock(key)
	harmony = max_harmony()
	harmony_changed.emit(harmony, max_harmony())
	show_message("A Heartbloom! Your Harmony grows to %d - for good." % max_harmony(), 5.0)


func damage(amount: int = 1) -> void:
	harmony = clampi(harmony - amount, 0, max_harmony())
	harmony_changed.emit(harmony, max_harmony())


func heal_full() -> void:
	harmony = max_harmony()
	harmony_changed.emit(harmony, max_harmony())


func show_message(text: String, duration: float = 3.5) -> void:
	message.emit(text, duration)


func mark_restored() -> void:
	if restored:
		return
	restored = true
	region_restored.emit()


# ---------------------------------------------------------------- settings

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for key in settings.keys():
		settings[key] = cfg.get_value("settings", key, settings[key])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in settings.keys():
		cfg.set_value("settings", key, settings[key])
	cfg.save(SETTINGS_PATH)


## Resolutions offered in Settings: common sizes that fit this screen.
func resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_size()
	var out: Array[Vector2i] = []
	for r in [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
			Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160)]:
		if r.x <= screen.x and r.y <= screen.y:
			out.append(r)
	if not out.has(screen):
		out.append(screen)
	return out


func chosen_resolution() -> Vector2i:
	var txt: String = settings.get("resolution", "")
	var screen := DisplayServer.screen_get_size()
	if txt == "" or not txt.contains("x"):
		return screen
	var parts := txt.split("x")
	var r := Vector2i(int(parts[0]), int(parts[1]))
	if r.x < 640 or r.y < 360:
		return screen
	return Vector2i(mini(r.x, screen.x), mini(r.y, screen.y))


## True when the game runs embedded inside the Godot editor's Game tab,
## where the window can't go fullscreen or change size.
## True when testing from the editor: debug shortcuts work and every region
## is open in the menu. The shareable launcher starts the game with
## "-- --play", which plays it straight like a finished game.
func dev_mode() -> bool:
	return OS.is_debug_build() and not OS.get_cmdline_user_args().has("--play")


func is_embedded() -> bool:
	var args := OS.get_cmdline_args()
	return "--embedded" in args or "--wid" in args


func apply_settings() -> void:
	var mode: int = int(settings.get("window_mode", 1))
	settings["fullscreen"] = mode != 0
	var res := chosen_resolution()
	var screen := DisplayServer.screen_get_size()
	var vp := get_viewport()
	if not is_embedded():
		if mode == 0:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(res)
			DisplayServer.window_set_position(DisplayServer.screen_get_position() + (screen - res) / 2)
		elif mode == 1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	# in fullscreen the window is the whole screen: a lower resolution renders
	# the 3D world at that size and scales it up (FSR), keeping the UI sharp
	if vp != null:
		if mode != 0 and res.y < screen.y:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = clampf(float(res.y) / float(screen.y), 0.5, 1.0)
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if settings["vsync"] else DisplayServer.VSYNC_DISABLED)
	Audio.apply_volumes()
	settings_changed.emit()


# ---------------------------------------------------------------- character

func _load_character() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CHARACTER_PATH) != OK:
		return
	for key in character.keys():
		character[key] = cfg.get_value("character", key, character[key])
	# characters saved before the Explorer look adopt it once (keeping the name)
	if int(cfg.get_value("character", "style_version", 1)) < STYLE_VERSION:
		for key in EXPLORER_LOOK.keys():
			character[key] = EXPLORER_LOOK[key]
		character["style_version"] = STYLE_VERSION
		save_character()


func save_character() -> void:
	var cfg := ConfigFile.new()
	for key in character.keys():
		cfg.set_value("character", key, character[key])
	cfg.save(CHARACTER_PATH)
	character_changed.emit()


# ---------------------------------------------------------------- input

func _setup_input_map() -> void:
	_add_keys("move_forward", [KEY_W, KEY_UP])
	_add_keys("move_back", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("jump", [KEY_SPACE])
	_add_keys("sprint", [KEY_SHIFT])
	_add_keys("wind_platform", [KEY_Q])
	_add_mouse("aim_zoom", MOUSE_BUTTON_RIGHT)
	_add_keys("alt_play", [KEY_R])
	_add_keys("switch_instrument", [KEY_V])
	_add_keys("target_enemy", [KEY_TAB])
	_add_mouse("play_note", MOUSE_BUTTON_LEFT)
	_add_keys("play_note", [KEY_F])
	_add_mouse("note_next", MOUSE_BUTTON_WHEEL_DOWN)
	_add_mouse("note_prev", MOUSE_BUTTON_WHEEL_UP)
	_add_keys("interact", [KEY_E])
	_add_keys("dash", [KEY_C, KEY_CTRL])
	_add_keys("toggle_map", [KEY_M])
	_add_keys("empowered_chord", [KEY_X])
	_add_keys("pause", [KEY_ESCAPE, KEY_P])
	var number_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7]
	for i in 7:
		_add_keys("note_%d" % (i + 1), [number_keys[i]])
	# Basic gamepad support.
	_add_joy_button("jump", JOY_BUTTON_A)
	_add_joy_button("play_note", JOY_BUTTON_X)
	_add_joy_button("alt_play", JOY_BUTTON_B)
	_add_joy_button("wind_platform", JOY_BUTTON_DPAD_DOWN)
	_add_joy_button("switch_instrument", JOY_BUTTON_DPAD_UP)
	_add_joy_button("target_enemy", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button("note_next", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button("note_prev", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("pause", JOY_BUTTON_START)
	_add_joy_button("interact", JOY_BUTTON_Y)
	_add_joy_button("dash", JOY_BUTTON_RIGHT_STICK)
	_add_joy_button("toggle_map", JOY_BUTTON_BACK)
	_add_joy_button("empowered_chord", JOY_BUTTON_LEFT_STICK)


func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


func _add_keys(action: String, keys: Array) -> void:
	_ensure_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _add_mouse(action: String, button: MouseButton) -> void:
	_ensure_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _add_joy_button(action: String, button: JoyButton) -> void:
	_ensure_action(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


# ---------------------------------------------------------------- key bindings

## The keyboard and mouse events bound to `action` (gamepad ones are left alone).
func kb_events(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey or ev is InputEventMouseButton:
			out.append(ev)
	return out


func _snapshot_default_binds() -> void:
	for entry in REBINDABLE:
		var a: String = entry[0]
		var evs: Array = []
		for ev in kb_events(a):
			evs.append((ev as InputEvent).duplicate())
		_default_binds[a] = evs


func _set_kb_events(action: String, evs: Array) -> void:
	for ev in kb_events(action):
		InputMap.action_erase_event(action, ev)
	for ev in evs:
		InputMap.action_add_event(action, ev)


func _same_event(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return (a as InputEventKey).physical_keycode == (b as InputEventKey).physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false


## Binds `action` to `ev` alone. Any other rebindable action that used the
## same key or button gives it up, so one key never does two things.
func rebind(action: String, ev: InputEvent) -> void:
	for entry in REBINDABLE:
		var other: String = entry[0]
		if other == action:
			continue
		for old in kb_events(other):
			if _same_event(old, ev):
				InputMap.action_erase_event(other, old)
	_set_kb_events(action, [ev])
	save_keybinds()


func reset_keybinds() -> void:
	for a in _default_binds.keys():
		var evs: Array = []
		for ev in _default_binds[a]:
			evs.append((ev as InputEvent).duplicate())
		_set_kb_events(a, evs)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KEYBIND_PATH))


func _event_code(ev: InputEvent) -> String:
	if ev is InputEventKey:
		return "key:%d" % int((ev as InputEventKey).physical_keycode)
	if ev is InputEventMouseButton:
		return "mouse:%d" % int((ev as InputEventMouseButton).button_index)
	return ""


func _event_from_code(code: String) -> InputEvent:
	var parts := code.split(":")
	if parts.size() != 2:
		return null
	if parts[0] == "key":
		var k := InputEventKey.new()
		k.physical_keycode = int(parts[1]) as Key
		return k
	if parts[0] == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = int(parts[1]) as MouseButton
		return m
	return null


func save_keybinds() -> void:
	var cfg := ConfigFile.new()
	for entry in REBINDABLE:
		var a: String = entry[0]
		var codes := PackedStringArray()
		for ev in kb_events(a):
			codes.append(_event_code(ev))
		cfg.set_value("binds", a, codes)
	cfg.save(KEYBIND_PATH)


func _load_keybinds() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(KEYBIND_PATH) != OK:
		return
	for entry in REBINDABLE:
		var a: String = entry[0]
		if not cfg.has_section_key("binds", a):
			continue
		var evs: Array = []
		for code in cfg.get_value("binds", a, PackedStringArray()):
			var ev := _event_from_code(String(code))
			if ev != null:
				evs.append(ev)
		_set_kb_events(a, evs)
	# keys saved before Tab targeted enemies: Tab used to switch instrument,
	# which moves to V
	if not cfg.has_section_key("binds", "target_enemy"):
		var inst: Array = []
		for ev in kb_events("switch_instrument"):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_TAB:
				var v := InputEventKey.new()
				v.physical_keycode = KEY_V
				inst.append(v)
			else:
				inst.append(ev)
		_set_kb_events("switch_instrument", inst)
	# keys saved before the zoom toggle existed: right click now zooms, so
	# take it off the instrument's second action
	if not cfg.has_section_key("binds", "aim_zoom"):
		var keep: Array = []
		for ev in kb_events("alt_play"):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				continue
			keep.append(ev)
		_set_kb_events("alt_play", keep)


## A short readable name for a key or mouse button.
func event_name(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var pk := (ev as InputEventKey).physical_keycode
		var shown := DisplayServer.keyboard_get_keycode_from_physical(pk)
		var t := OS.get_keycode_string(shown if shown != KEY_NONE else pk)
		return t if t != "" else "?"
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "Left click"
			MOUSE_BUTTON_RIGHT:
				return "Right click"
			MOUSE_BUTTON_MIDDLE:
				return "Middle click"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel down"
			MOUSE_BUTTON_XBUTTON1:
				return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2:
				return "Mouse 5"
		return "Mouse %d" % int((ev as InputEventMouseButton).button_index)
	return "?"


## What `action` is bound to, for showing in the UI ("W / Up").
func binding_text(action: String) -> String:
	var names := PackedStringArray()
	for ev in kb_events(action):
		names.append(event_name(ev))
	return " / ".join(names) if not names.is_empty() else "Unbound"
