extends RefCounted
# Original, deterministically synthesized mono Foley. No external samples.
# Canvas friction has a low-passed noise grain; the weighted buckle arrives
# only after the satchel has come to rest, never as a UI confirmation chime.
static func render(id: String) -> AudioStreamWAV:
 const RATE := 22050
 var duration := 1.39 if id == "bag" else 1.10
 var frames := ceili(duration * RATE)
 var data := PackedByteArray()
 data.resize(frames*2)
 var rng := RandomNumberGenerator.new()
 rng.seed = 90628
 var low := 0.0
 for i in frames:
  var t := float(i)/RATE
  low = lerpf(low,rng.randf_range(-1.0,1.0),0.105)
  var value := 0.0
  if id == "bag":
   var rub := smoothstep(0.10,0.27,t)*(1.0-smoothstep(0.55,0.80,t))
   value = low * rub * (0.24 + 0.05*sin(t*44))
   var land := maxf(t-0.74,0.0)
   var thunk := smoothstep(0.0,0.023,land)*exp(-land*22.0)
   value += sin(TAU*(79.0*land+0.27*(1.0-exp(-land*30))))*thunk*0.19
   var tap := maxf(t-1.19,0.0)
   value += smoothstep(0.0,0.008,tap)*exp(-tap*37.0)*(0.038*sin(TAU*686*tap)+0.022*sin(TAU*1010*tap))
  else:
   for onset in [0.10,0.28,0.71]:
    var tick := maxf(t-float(onset),0.0)
    var distance_gain := 0.72 if onset > 0.6 else 1.0
    value += distance_gain*smoothstep(0.0,0.026,tick)*exp(-tick*13.0)*(0.095*sin(TAU*120*tick)+low*0.10)
  value *= smoothstep(0.0,0.02,t)*(1.0-smoothstep(duration-0.07,duration-0.001,t))
  data.encode_s16(i*2,roundi(value*32767.0))
 var stream := AudioStreamWAV.new()
 stream.format = AudioStreamWAV.FORMAT_16_BITS
 stream.mix_rate = RATE
 stream.data = data
 return stream
