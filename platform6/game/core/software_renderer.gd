extends RefCounted
# True when no graphics card is drawing the picture. Multisampling costs a card
# next to nothing but costs a processor more than the rest of Lantern Lane put
# together, so main.gd smooths edges in the finishing pass there instead.
const NAMES := ["llvmpipe","softpipe","swiftshader","software","basic render","warp"]
static var _known := -1

static func matches(adapter: String) -> bool:
	for name_ in NAMES: if name_ in adapter.to_lower(): return true
	return false

static func active() -> bool:
	if _known < 0:
		var adapter := RenderingServer.get_video_adapter_name()
		# Browsers hide the adapter behind a generic name; ask WebGL directly.
		if OS.has_feature("web"):
			adapter += " "+str(JavaScriptBridge.eval("(()=>{try{const g=document.createElement('canvas').getContext('webgl2');const e=g.getExtension('WEBGL_debug_renderer_info');const n=g.getParameter(e?e.UNMASKED_RENDERER_WEBGL:g.RENDERER);const l=g.getExtension('WEBGL_lose_context');if(l)l.loseContext();return String(n)}catch(_){return ''}})()",true))
		_known = int(matches(adapter))
	return _known == 1
