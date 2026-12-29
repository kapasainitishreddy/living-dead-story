extends RefCounted
# How large the interface is drawn, from the screen a person actually holds.
# The layout is authored at 1280x720. Shrinking it onto a phone made its small
# type about 8 px high; this enlarges the whole interface instead (type, touch
# targets and panels together) until it is readable, and leaves large screens alone.
const DESIGN := Vector2(1280,720)
const SMALLEST_TYPE := 15.0 # design units: the controls line
const READABLE := 12.0      # density-independent pixels
const TOUCH_HEIGHT := 60.0  # design units: every choice in touch mode
const TOUCH_TARGET := 44.0  # density-independent pixels
const LEAST_ROOM := Vector2(800,440) # panels are never given less than this

static func density() -> float:
	return maxf(1.0,DisplayServer.screen_get_scale())

static func factor(window: Vector2, density_: float, text_scale: float, touch: bool) -> float:
	if window.x < 1.0 or window.y < 1.0: return 1.0
	var fit := minf(window.x/DESIGN.x,window.y/DESIGN.y)
	var shown := fit/maxf(density_,0.1)
	# Large text already enlarges its own type; do not count it twice.
	var need := READABLE/(SMALLEST_TYPE*clampf(text_scale,1.0,1.4)*shown)
	if touch: need = maxf(need,TOUCH_TARGET/(TOUCH_HEIGHT*shown))
	var room := window/fit
	return clampf(need,1.0,maxf(1.0,minf(room.x/LEAST_ROOM.x,room.y/LEAST_ROOM.y)))
