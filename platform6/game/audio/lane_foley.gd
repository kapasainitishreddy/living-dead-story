extends Node
# Original, deterministic one-shots for Lantern Lane: every sample is computed
# here. No recording, download or music. Shares the player's Master/Effects.
const RATE := 22050
# seconds, body Hz, body decay, noise mix, noise smoothing (0 bright..1 dull), tremolo Hz
const CUES := {
	"chop": [0.11,190.0,48.0,0.50,0.35,0.0], "rinse": [0.70,0.0,1.0,0.60,0.55,9.0],
	"sizzle": [1.10,0.0,1.0,0.50,0.05,27.0], "stir": [0.42,240.0,11.0,0.40,0.70,5.0],
	"serve": [0.40,760.0,10.0,0.12,0.40,0.0], "leaves": [0.45,0.0,1.0,0.75,0.30,14.0],
	"drain": [1.20,92.0,2.6,0.55,0.80,7.0], "lamp": [0.60,520.0,6.5,0.05,0.50,0.0],
	"coin": [0.32,1480.0,13.0,0.03,0.20,0.0], "shutter": [0.12,310.0,60.0,0.55,0.10,0.0],
	"purr": [1.30,54.0,0.9,0.35,0.88,24.0], "lead": [0.26,2100.0,18.0,0.22,0.10,31.0],
	"paper": [0.30,0.0,1.0,0.62,0.18,19.0], "door": [0.50,120.0,9.0,0.30,0.75,0.0]
}
var player: AudioStreamPlayer
# A coin lands with the sound that earned it. One player would drop the first:
# changing a player's stream stops whatever it was playing.
var purse: AudioStreamPlayer
var cache := {}
var last_cue := ""

func _ready():
	player = AudioStreamPlayer.new()
	player.name = "LaneFoley"
	player.max_polyphony = 3
	add_child(player)
	purse = AudioStreamPlayer.new()
	purse.name = "LanePurse"
	add_child(purse)

func apply_settings(settings: Dictionary):
	var level := float(settings.get("master",0.8))*float(settings.get("effects",0.6))*0.7
	for voice in [player,purse]: voice.volume_db = linear_to_db(level) if level > 0.0 else -80.0

func stream(kind: String) -> AudioStreamWAV:
	if cache.has(kind): return cache[kind]
	var c: Array = CUES[kind]
	var count := int(RATE*c[0])
	var bytes := PackedByteArray()
	bytes.resize(count*2)
	var noise := RandomNumberGenerator.new()
	noise.seed = kind.hash()
	var smooth := 0.0
	for i in count:
		var t := float(i)/RATE
		var left := 1.0-float(i)/count
		smooth = lerpf(noise.randf_range(-1.0,1.0),smooth,c[4])
		var body := (sin(TAU*c[1]*t)+0.35*sin(TAU*c[1]*2.76*t))*exp(-t*c[2]) if c[1] > 0.0 else 0.0
		var flutter := 1.0 if c[5] == 0.0 else 0.62+0.38*sin(TAU*c[5]*t)
		var wave: float = (body*(1.0-c[3])+smooth*c[3]*flutter)*minf(1.0,i/110.0)*pow(left,1.6)
		bytes.encode_s16(i*2,clampi(roundi(wave*0.36*32767.0),-32768,32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	cache[kind] = wav
	return wav

func play(kind: String):
	if not CUES.has(kind): return
	last_cue = kind
	var voice := purse if kind == "coin" else player
	voice.stream = stream(kind)
	if DisplayServer.get_name() != "headless" and voice.volume_db > -79.0: voice.play()

func hush():
	for voice in [player,purse]:
		voice.stop()
		voice.stream = null

func _exit_tree():
	hush()
	cache.clear()
