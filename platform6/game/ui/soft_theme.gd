extends RefCounted
# One quiet look for every choice. The focused one is lit amber, because a thin
# outline is easy to lose from a sofa or at large text sizes.
const AMBER := Color("f0c27a")
const CREAM := Color("f4ecdc")

static func plate(fill: Color, edge := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(12)
	box.border_color = edge
	box.set_border_width_all(width)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

static func build() -> Theme:
	var theme := Theme.new()
	for kind in ["Button","OptionButton","CheckButton"]:
		theme.set_stylebox("normal",kind,plate(Color(0.62,0.74,0.92,0.10)))
		theme.set_stylebox("hover",kind,plate(Color(0.72,0.82,0.96,0.19)))
		theme.set_stylebox("pressed",kind,plate(Color(0.94,0.76,0.48,0.30)))
		theme.set_stylebox("hover_pressed",kind,plate(Color(0.72,0.82,0.96,0.19)))
		theme.set_stylebox("disabled",kind,plate(Color(0.62,0.74,0.92,0.03)))
		theme.set_stylebox("focus",kind,plate(Color(0.94,0.76,0.48,0.16),AMBER,3))
		theme.set_color("font_color",kind,CREAM)
		theme.set_color("font_hover_color",kind,Color.WHITE)
		theme.set_color("font_focus_color",kind,Color("fff6e2"))
		theme.set_color("font_pressed_color",kind,Color("fff6e2"))
		theme.set_color("font_hover_pressed_color",kind,Color.WHITE)
		theme.set_color("font_disabled_color",kind,Color(0.80,0.83,0.88,0.66))
	return theme
