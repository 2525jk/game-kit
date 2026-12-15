class_name LightStyle
extends Resource
## How the lighting looks: the comic-book settings of composite.gdshader. The game's is
## resources/lighting/comic_style.tres (Lighting.STYLE): open it and change the numbers
## in the Inspector to tune the look. See composite.gdshader for what each one does.

## World pixels per light pixel: 1 reads the light smooth (clean curved edges); 2 (the
## light buffer's own) or 4 cut it into blocks, for chunkier light.
@export_enum("1:1", "2:2", "4:4") var light_pixel: int = 1
## How far the light is blurred before the tones are cut, in light-buffer pixels (2 world
## pixels each): takes the grain out of the light pass, so the tones' edges and the ink line
## follow clean curves. 0 leaves it grainy. (The blur doesn't cross wall edges.)
@export_range(0, 4) var smoothing: int = 2

@export_group("Light pass")
## Rays each light-buffer pixel casts through the walls' distance field (more: smoother
## shadows, dearer).
@export_range(4, 32) var rays: int = 12
## How far light carries before it has mostly faded, in world pixels.
@export_range(40.0, 600.0) var reach: float = 170.0

@export_group("Tones")
## How much light (on top of the ambient) each tone starts at: x mid, y lit, z hot.
@export var tone_starts: Vector3 = Vector3(0.2, 0.5, 1.15)
## How bright the shadow tone is, times the ambient (the biome's darkness): over 1 lifts the dark.
@export_range(0.5, 3.0) var shadow_level: float = 1.35
## How bright the mid and lit tones show the world (over 1 brightens it).
@export_range(0.0, 1.5) var mid_level: float = 0.5
@export_range(0.0, 1.5) var lit_level: float = 0.92
## How much brighter the hot core of strong light is (times the colours, so dark pixels stay dark).
@export_range(0.0, 1.0) var hot_mix: float = 0.2
## How strongly the hot core shimmers with glitchy rainbow colours (0 = not at all).
@export_range(0.0, 1.0) var iridescence: float = 0.25
## The share of the hot core's pixel rows whose colours jump at a time (the glitch).
@export_range(0.0, 1.0) var iridescence_glitch: float = 0.12

@export_group("Halftone")
## How wide the dotted change from one tone to the next is, as a share of where it starts.
@export_range(0.0, 2.0) var halftone_width: float = 0.35
## World pixels between halftone dots along a row.
@export_range(2.0, 12.0) var halftone_size: float = 9.0

@export_group("Colour")
## How much stronger lights' colours get, and the ambient's colour in shadow.
@export_range(0.0, 3.0) var light_saturation: float = 0.6
@export_range(0.0, 3.0) var shadow_saturation: float = 0.3
## Extra saturation for colours in the light.
@export_range(0.0, 1.0) var vivid: float = 0.35
## How much shadow greys out the colours under it.
@export_range(0.0, 1.0) var shadow_flatten: float = 0.2

@export_group("Ink")
## How strongly pools of light are outlined in ink (0 = no line).
@export_range(0.0, 1.0) var ink_strength: float = 0.0
## The tone the ink line goes round: 1 is where the mid tone turns solid (the dots outside it).
@export_range(0.25, 2.5) var ink_tone: float = 1.0
## How dark the ink is, times the shadow colour.
@export_range(0.0, 1.0) var ink_darkness: float = 0.35
## How many world pixels wide the ink line is.
@export_range(1, 3) var ink_width: int = 1
## How much diagonal hatching darkens deep shadow (0 = none), and world pixels between lines.
@export_range(0.0, 1.0) var hatching: float = 0.0
@export_range(3.0, 16.0) var hatch_spacing: float = 6.0

@export_group("Mood")
## Contact shadows: how much open floor darkens toward walls, racks and platforms (0 =
## none), within how many world pixels of them, and the share of it in side rooms.
@export_range(0.0, 1.0) var occlusion: float = 0.0
@export_range(2.0, 48.0) var occlusion_reach: float = 14.0
@export_range(0.0, 1.0) var occlusion_face_on: float = 0.5
## Top-down, how far the contact shadow leans toward the camera (the floor at things' front
## faces takes it), and the share of it round their sides and backs.
@export_range(0.0, 16.0) var occlusion_lean: float = 6.0
@export_range(0.0, 1.0) var occlusion_round: float = 0.4
## The vignette: how much the view's corners darken (0 = none), and where it starts (0 the
## middle of the view .. 1 its corners).
@export_range(0.0, 1.0) var vignette: float = 0.0
@export_range(0.0, 1.0) var vignette_start: float = 0.55
## World pixels between the fine dots the contact shadows and the vignette are printed in.
@export_range(2.0, 8.0) var mood_dots: float = 4.0


## Where the lightmap is capped: just past the hot tone's start, so self-lit art (far more
## light than that on its own pixels) is hot and no more (see cap.gdshader).
func light_cap() -> float:
	return tone_starts.z * (1.0 + halftone_width * 0.5 + 0.1)


## Gives `material` (composite.gdshader's) these settings. (The light pass's `rays` and
## `reach`, `smoothing` and the cap go to the light buffer's own passes: Lighting pushes them.)
func apply(material: ShaderMaterial) -> void:
	for setting: String in ["light_pixel", "tone_starts", "shadow_level", "mid_level", "lit_level", "hot_mix",
			"iridescence", "iridescence_glitch", "halftone_width",
			"halftone_size", "light_saturation", "shadow_saturation", "vivid", "shadow_flatten",
			"ink_strength", "ink_tone", "ink_darkness", "ink_width", "hatching", "hatch_spacing",
			"occlusion", "occlusion_reach", "occlusion_face_on", "occlusion_lean", "occlusion_round",
			"vignette", "vignette_start", "mood_dots"]:
		material.set_shader_parameter(setting, float(get(setting)) if setting in ["light_pixel", "ink_width"] else get(setting))
