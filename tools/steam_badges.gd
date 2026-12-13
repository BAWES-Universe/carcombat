extends SceneTree
## Original achievement artwork, CC0 1.0. Generate the Steamworks PNGs with
## godot --headless --path . -s tools/steam_badges.gd -- /absolute/output/folder
## SVG shapes share the HUD's cut corners and three racing stripes.
const ART := {
	"JH_GRID": ["ff8448", """
	<path fill="@paper" d="M56 176 84 67h19L75 176zM109 67h91l-24 79H85z"/>
	<path fill="@bg" d="M131 67h23l-8 26h-23zm46 0h23l-8 26h-23zm-77 26h23l-8 27H92zm46 0h23l-8 27h-23zm-31 27h23l-8 26h-23zm46 0h23l-8 26h-23z"/>"""],
	"JH_FIRST_WIN": ["ffca51", """
	<path fill="@accent" d="m80 108 50-44h32l-28 93h34l-7 24H67l8-24h32l17-57-28 24z"/>
	<path fill="@paper" d="m80 108 50-44h32l-3 10-46 39-9 2-8 9zM75 157h93l-3 10H72z"/>"""],
	"JH_NIGHT_SHIFT": ["b6abff", """
	<path fill="@accent" d="M151 59a65 65 0 1 0 42 90A66 66 0 0 1 151 59"/>
	<path fill="@paper" d="m155 82 6 15 15 6-15 6-6 15-6-15-15-6 15-6zM180 57l4 9 9 4-9 4-4 9-4-9-9-4 9-4z"/>
	<path fill="@bg" d="M82 188v-24h20l8-43 8 43h14l7-26 6 26h32v27H82"/>
	<circle cx="110" cy="131" r="14" fill="@bg"/><circle cx="139" cy="146" r="10" fill="@bg"/>"""],
	"JH_CLEAN": ["6ceaff", """
	<path fill="@accent" d="m128 57 63 25-10 54-53 54-53-54-10-54z"/>
	<path fill="@bg" d="m128 73 44 18-8 39-36 38-36-38-8-39z"/>
	<path fill="@paper" d="m128 86 9 24 24 9-24 9-9 24-9-24-24-9 24-9z"/>"""],
	"JH_THE_SIX": ["ff8146", """
	<path fill="@accent" d="m128 55 25 16-25 28-25-28zm0 136-25-16 25-28 25 28zM70 89l26-9 12 38-39-7zm116 0 1 22-39 7 12-38zM70 157l-1-22 39-7-12 38zm116 0-26 9-12-38 39 7z"/>
	<path fill="@paper" d="m128 103 19 20-19 20-19-20z"/>"""],
	"JH_FINAL_CALL": ["ffca51", """
	<path fill="none" stroke="@accent" stroke-width="13" d="M100 81H63q0 47 45 48m48-48h37q0 47-45 48"/>
	<path fill="@accent" d="M82 61h92q0 68-36 83v20h25v16H93v-16h25v-20Q82 129 82 61"/>
	<path fill="@paper" d="M82 61h92v12H82zm8 14h14q0 41 24 62Q99 124 90 75"/>
	<path fill="@bg" d="m128 79 6 13 14 5-14 4-6 14-6-14-14-4 14-5z"/>"""],
	"JH_PEARL_RUN": ["6ceaff", """
	<circle cx="128" cy="103" r="43" fill="@accent"/><circle cx="133" cy="97" r="34" fill="@paper"/>
	<circle cx="144" cy="87" r="10" fill="#ffffff"/>
	<path fill="@accent" d="m57 119 54 39 17-4 17 4 54-39-21 41-35 20h-30l-35-20z"/>
	<path fill="@paper" d="M62 103 50 78l19 10 10 27zm132 0 12-25-19 10-10 27z"/>"""],
	"JH_CONTRACTOR": ["abd868", """
	<path fill="@paper" d="M78 62h113l-24 117H54z"/>
	<path fill="@bg" d="M90 75h86l-18 91H71z"/>
	<path fill="none" stroke="@accent" stroke-width="15" d="m91 111 23 25 52-54"/>
	<path fill="@paper" d="m127 86 5-24h24l-4 16zM49 92h27l-3 11H36zm-15 33h34l-3 11H29z"/>"""],
	"JH_TRIPLE_GOLD": ["ffca51", """
	<path fill="@accent" d="m54 84 51 34 23-55 23 55 51-34-23 73H77zm26 82h96l-5 14H85z"/>
	<path fill="@paper" d="m54 84 26 18 17 55H77zm74-21 23 55 51-34-6 20-51 33-22-62z"/>
	<path fill="@bg" d="m128 110 14 22-14 16-14-16z"/>"""]
}
const FRAME := """
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256">
<path fill="@bg" d="M0 0h256v256H0z"/>
<path fill="@accent" opacity=".14" d="M0 154 256 85v54L0 212zM0 23 256 0v12L0 62z"/>
<path fill="none" stroke="@accent" stroke-width="8" d="M54 17h186v180l-42 42H16V55z"/>
<path fill="@accent" d="M21 39 56 5h43L62 39zm50 0 35-34h13L85 39zm23 0 35-34h13l-34 34z"/>
@mark
<path fill="@accent" d="M33 203h68l10 10-10 10H33zm190 0h-68l-10 10 10 10h47zm-95-6 16 16-16 16-16-16z"/>
</svg>
"""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Supply an absolute output directory after --")
		quit(1)
		return
	var sheet := Image.create_empty(6 * 160, 3 * 160, false, Image.FORMAT_RGB8)
	sheet.fill(Color("1c2531"))
	var index := 0
	for id in ART:
		for locked in [false, true]:
			var shape: String = FRAME.replace("@mark", ART[id][1])
			shape = shape.replace("@accent", "#536174" if locked else "#" + ART[id][0])
			shape = shape.replace("@paper", "#718197" if locked else "#fff4df")
			shape = shape.replace("@bg", "#121a24" if locked else "#09111e")
			if locked:
				shape = shape.replace("#ffffff", "#718197")
			var image := Image.new()
			var path := args[0].path_join(id + ("_locked" if locked else "") + ".png")
			if image.load_svg_from_string(shape, 4.0) != OK:
				quit(1)
				return
			image.convert(Image.FORMAT_RGB8)
			image.resize(256, 256, Image.INTERPOLATE_LANCZOS)
			if image.save_png(path) != OK:
				quit(1)
				return
			image.resize(144, 144, Image.INTERPOLATE_LANCZOS)
			var p := Vector2i(index % 3 + (3 if locked else 0), index / 3)
			sheet.blit_rect(image, Rect2i(0, 0, 144, 144), p * 160 + Vector2i(8, 8))
		index += 1
	quit(sheet.save_png(args[0].path_join("preview.png")))
