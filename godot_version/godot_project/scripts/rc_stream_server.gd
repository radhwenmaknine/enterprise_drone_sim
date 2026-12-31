class_name RcStreamServer
extends RefCounted
## Lightweight localhost-only (127.0.0.1:8080) HTTP + MJPEG streaming server
## for displaying the drone gimbal camera + DJI Pilot 2 HUD on the DJI RC Plus via `adb reverse`.

const BIND_HOST := "127.0.0.1"
const DEFAULT_PORT := 8080
const BOUNDARY := "rcplusframe"

var port := DEFAULT_PORT
var _server: TCPServer
var _clients: Array[Dictionary] = [] # {"peer": StreamPeerTCP, "buf": String, "is_stream": bool, "last_seq": int}
var _mutex := Mutex.new()

# Latest encoded JPEG frame & sequence counter (drops old frames automatically)
var _latest_jpeg := PackedByteArray()
var _frame_seq := 0
var _telemetry_json := "{}"
var _pending_cmds: Array[Dictionary] = []

# Off-thread JPEG encoder state
var _enc_thread: Thread
var _enc_stop := false
var _enc_sem := Semaphore.new()
var _pending_img: Image
var _pending_capture_usec := 0
var _jpeg_quality := 0.72
var _encode_ms := 0.0
var _latency_ms := 0.0
var _stream_fps := 0.0
var _fps_count := 0
var _fps_window_start := 0.0

func start(listen_port: int = DEFAULT_PORT) -> bool:
	stop()
	port = listen_port
	_server = TCPServer.new()
	var err := _server.listen(port, BIND_HOST)
	if err != OK:
		if err == ERR_ALREADY_IN_USE:
			push_warning("RcStreamServer: le port %s:%d est deja occupe (ERR_ALREADY_IN_USE). Flux HTTP desactive." % [BIND_HOST, port])
		else:
			push_warning("RcStreamServer: impossible d'ouvrir %s:%d (code %d)." % [BIND_HOST, port, err])
		_server = null
		return false
	_enc_stop = false
	_fps_window_start = Time.get_ticks_msec() / 1000.0
	_enc_thread = Thread.new()
	_enc_thread.start(_encoder_loop)
	return true

func stop() -> void:
	_enc_stop = true
	_enc_sem.post()
	if _enc_thread != null and _enc_thread.is_started():
		_enc_thread.wait_to_finish()
		_enc_thread = null
	for c in _clients:
		var peer: StreamPeerTCP = c["peer"]
		peer.disconnect_from_host()
	_clients.clear()
	if _server != null:
		_server.stop()
		_server = null

func is_running() -> bool:
	return _server != null and _server.is_listening()

func has_stream_clients() -> bool:
	for c in _clients:
		if bool(c["is_stream"]):
			return true
	return false

func is_encoder_busy() -> bool:
	_mutex.lock()
	var busy := (_pending_img != null)
	_mutex.unlock()
	return busy

func set_jpeg_quality(q: float) -> void:
	_mutex.lock()
	_jpeg_quality = clampf(q, 0.25, 0.95)
	_mutex.unlock()

func submit_image(img: Image) -> bool:
	## Non-blocking: drops any un-encoded pending image and queues the newest one.
	if img == null or img.is_empty():
		return false
	_mutex.lock()
	var had_pending := (_pending_img != null)
	_pending_img = img
	_pending_capture_usec = Time.get_ticks_usec()
	_mutex.unlock()
	if not had_pending:
		_enc_sem.post()
	return true

func submit_jpeg_direct(jpg: PackedByteArray) -> void:
	if jpg.is_empty():
		return
	_mutex.lock()
	_latest_jpeg = jpg
	_frame_seq += 1
	_mutex.unlock()
	_count_fps()

func set_telemetry(data: Dictionary) -> void:
	var js := JSON.stringify(data)
	_mutex.lock()
	_telemetry_json = js
	_mutex.unlock()

func pop_commands() -> Array[Dictionary]:
	_mutex.lock()
	var out := _pending_cmds.duplicate()
	_pending_cmds.clear()
	_mutex.unlock()
	return out

func get_stats() -> Dictionary:
	_mutex.lock()
	var seq := _frame_seq
	var ems := _encode_ms
	var lms := _latency_ms
	var fps := _stream_fps
	_mutex.unlock()
	return {
		"running": is_running(),
		"port": port,
		"clients": _clients.size(),
		"stream_clients": _count_stream_clients(),
		"frame_seq": seq,
		"encode_ms": ems,
		"latency_ms": lms,
		"fps": fps,
	}

func _count_stream_clients() -> int:
	var n := 0
	for c in _clients:
		if bool(c["is_stream"]):
			n += 1
	return n

func _count_fps() -> void:
	_fps_count += 1
	var now := Time.get_ticks_msec() / 1000.0
	var dt := now - _fps_window_start
	if dt >= 1.0:
		_mutex.lock()
		_stream_fps = float(_fps_count) / dt
		_mutex.unlock()
		_fps_count = 0
		_fps_window_start = now

func _encoder_loop() -> void:
	while not _enc_stop:
		_enc_sem.wait()
		if _enc_stop:
			break
		_mutex.lock()
		var img := _pending_img
		var cap_usec := _pending_capture_usec
		_pending_img = null
		var q := _jpeg_quality
		_mutex.unlock()
		if img == null or img.is_empty():
			continue
		var t0 := Time.get_ticks_usec()
		var jpg := img.save_jpg_to_buffer(q)
		var now_usec := Time.get_ticks_usec()
		var dt_ms := float(now_usec - t0) / 1000.0
		var lat_ms := float(now_usec - cap_usec) / 1000.0
		if not jpg.is_empty():
			_mutex.lock()
			_latest_jpeg = jpg
			_frame_seq += 1
			_encode_ms = dt_ms
			_latency_ms = lat_ms
			_mutex.unlock()
			_count_fps()

func poll() -> void:
	if _server == null:
		return
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if peer != null:
			peer.set_no_delay(true)
			_clients.append({"peer": peer, "buf": "", "is_stream": false, "last_seq": -1})

	_mutex.lock()
	var jpg := _latest_jpeg
	var seq := _frame_seq
	var telem := _telemetry_json
	var ems := _encode_ms
	var lms := _latency_ms
	var fps := _stream_fps
	_mutex.unlock()

	var i := _clients.size() - 1
	while i >= 0:
		var c: Dictionary = _clients[i]
		var peer: StreamPeerTCP = c["peer"]
		peer.poll()
		var st := peer.get_status()
		if st == StreamPeerTCP.STATUS_NONE or st == StreamPeerTCP.STATUS_ERROR:
			_clients.remove_at(i)
			i -= 1
			continue

		if not bool(c["is_stream"]):
			var avail := peer.get_available_bytes()
			if avail > 0:
				var res := peer.get_utf8_string(avail)
				c["buf"] = str(c["buf"]) + res
				if str(c["buf"]).contains("\r\n\r\n"):
					var req_line := str(c["buf"]).split("\r\n")[0]
					var raw_url := "/"
					var parts := req_line.split(" ")
					if parts.size() >= 2:
						raw_url = parts[1]
					var q_split := raw_url.split("?")
					var path := q_split[0]
					var query := q_split[1] if q_split.size() > 1 else ""
					if path == "/stream.mjpg":
						var hdr := "HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=%s\r\nCache-Control: no-cache, no-store, must-revalidate\r\nPragma: no-cache\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n" % BOUNDARY
						peer.put_data(hdr.to_utf8_buffer())
						c["is_stream"] = true
						c["last_seq"] = -1
					elif path == "/telemetry.json":
						_send_http(peer, "200 OK", "application/json; charset=utf-8", telem.to_utf8_buffer())
						peer.disconnect_from_host()
						_clients.remove_at(i)
					elif path == "/health":
						var hjson := JSON.stringify({"ok": true, "fps": snappedf(fps, 0.1), "encode_ms": snappedf(ems, 0.1), "latency_ms": snappedf(lms, 0.1), "seq": seq, "clients": _clients.size()})
						_send_http(peer, "200 OK", "application/json; charset=utf-8", hjson.to_utf8_buffer())
						peer.disconnect_from_host()
						_clients.remove_at(i)
					elif path == "/cmd":
						_enqueue_query_cmd(query)
						_send_http(peer, "200 OK", "application/json; charset=utf-8", "{\"ok\":true}".to_utf8_buffer())
						peer.disconnect_from_host()
						_clients.remove_at(i)
					elif path == "/frame.jpg":
						if jpg.is_empty():
							_send_http(peer, "503 Service Unavailable", "text/plain", "No frame yet".to_utf8_buffer())
						else:
							_send_http(peer, "200 OK", "image/jpeg", jpg)
						peer.disconnect_from_host()
						_clients.remove_at(i)
					else:
						var html := _build_rc_html()
						_send_http(peer, "200 OK", "text/html; charset=utf-8", html.to_utf8_buffer())
						peer.disconnect_from_host()
						_clients.remove_at(i)
		else:
			if not jpg.is_empty() and seq != int(c["last_seq"]):
				var part_hdr := ("--%s\r\nContent-Type: image/jpeg\r\nContent-Length: %d\r\n\r\n" % [BOUNDARY, jpg.size()]).to_utf8_buffer()
				var pkt := PackedByteArray()
				pkt.append_array(part_hdr)
				pkt.append_array(jpg)
				pkt.append_array("\r\n".to_utf8_buffer())
				var err := peer.put_data(pkt)
				if err != OK:
					peer.disconnect_from_host()
					_clients.remove_at(i)
					i -= 1
					continue
				c["last_seq"] = seq
		i -= 1

func _enqueue_query_cmd(query: String) -> void:
	if query.is_empty():
		return
	var cmd := {}
	for pair in query.split("&"):
		var kv := pair.split("=")
		if kv.size() == 2:
			cmd[kv[0]] = kv[1]
	if not cmd.is_empty():
		_mutex.lock()
		_pending_cmds.append(cmd)
		_mutex.unlock()

func _send_http(peer: StreamPeerTCP, status_txt: String, content_type: String, body: PackedByteArray) -> void:
	var hdr := ("HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache, no-store\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n" % [status_txt, content_type, body.size()]).to_utf8_buffer()
	var pkt := PackedByteArray()
	pkt.append_array(hdr)
	pkt.append_array(body)
	peer.put_data(pkt)

static func make_test_image(w: int = 1280, h: int = 720) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.05, 0.09, 0.14))
	var bars := [Color(0.9, 0.9, 0.9), Color(0.9, 0.8, 0.1), Color(0.1, 0.85, 0.9), Color(0.1, 0.85, 0.25), Color(0.85, 0.2, 0.85), Color(0.9, 0.15, 0.15), Color(0.1, 0.35, 0.95)]
	var bw := int(w / bars.size())
	for bi in range(bars.size()):
		img.fill_rect(Rect2i(bi * bw, 0, bw, 80), bars[bi])
	img.fill_rect(Rect2i(w / 2 - 60, h / 2 - 2, 120, 4), Color(0.2, 0.9, 1.0))
	img.fill_rect(Rect2i(w / 2 - 2, h / 2 - 60, 4, 120), Color(0.2, 0.9, 1.0))
	img.fill_rect(Rect2i(w / 2 - 140, h / 2 + 80, 280, 44), Color(0.08, 0.72, 0.36))
	return img

func _build_rc_html() -> String:
	return _PILOT2_HTML

const _PILOT2_HTML := """<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>DJI Pilot 2 — RC Plus Live</title>
<style>
  :root { --bg:rgba(8,14,22,0.74); --bd:rgba(70,130,180,0.42); --cyan:#38bdf8; --green:#22c55e; --amber:#f59e0b; --red:#ef4444; }
  html,body { margin:0; padding:0; width:100vw; height:100vh; overflow:hidden; background:#04070c; color:#eaf4ff; font-family:system-ui,-apple-system,sans-serif; user-select:none; }
  #feed { position:fixed; inset:0; width:100vw; height:100vh; object-fit:cover; background:#04070c; }
  #hud { position:fixed; inset:0; pointer-events:none; display:flex; flex-direction:column; justify-content:space-between; padding:10px 14px; box-sizing:border-box; }
  .topbar { display:flex; justify-content:space-between; align-items:center; gap:8px; flex-wrap:wrap; }
  .pill { background:var(--bg); border:1px solid var(--bd); border-radius:7px; padding:4px 10px; font-size:12px; font-weight:700; display:inline-flex; align-items:center; gap:6px; backdrop-filter:blur(4px); }
  .group { display:flex; align-items:center; gap:6px; }
  .ok { color:var(--green); } .warn { color:var(--amber); } .err { color:var(--red); } .cy { color:var(--cyan); }
  #alert { display:none; align-self:center; background:rgba(185,28,28,0.88); border:1px solid #fca5a5; color:#fff; padding:6px 16px; border-radius:8px; font-weight:800; font-size:13px; letter-spacing:0.4px; }
  .center-reticle { position:fixed; left:50%; top:50%; transform:translate(-50%,-50%); pointer-events:none; width:90px; height:90px; }
  .gimbal-box { position:fixed; right:16px; top:50%; transform:translateY(-50%); background:var(--bg); border:1px solid var(--bd); border-radius:8px; padding:8px 10px; text-align:center; font-size:12px; font-weight:700; }
  .gimbal-bar { width:6px; height:84px; background:rgba(255,255,255,0.14); border-radius:3px; margin:6px auto 0; position:relative; }
  .gimbal-dot { position:absolute; left:-3px; width:12px; height:6px; border-radius:3px; background:var(--cyan); }
  .botbar { display:flex; justify-content:space-between; align-items:flex-end; gap:10px; }
  .map-card { background:var(--bg); border:1px solid var(--bd); border-radius:10px; padding:6px; pointer-events:auto; }
  .telem-card { background:var(--bg); border:1px solid var(--bd); border-radius:10px; padding:8px 14px; display:grid; grid-template-columns:repeat(4,auto); gap:6px 16px; font-size:12px; }
  .tlbl { font-size:10px; color:#8ba6c2; font-weight:600; }
  .tval { font-size:15px; font-weight:800; font-variant-numeric:tabular-nums; }
  .cam-btns { display:flex; gap:6px; pointer-events:auto; }
  button.cbtn { pointer-events:auto; background:var(--bg); color:#d8e9fa; border:1px solid var(--bd); border-radius:7px; padding:6px 11px; font-size:12px; font-weight:700; cursor:pointer; }
  button.cbtn.act { background:rgba(14,165,233,0.36); border-color:var(--cyan); color:#fff; }
</style>
</head>
<body>
  <img id="feed" src="/stream.mjpg" alt="Flux caméra drone">
  <svg class="center-reticle" viewBox="0 0 90 90">
    <line x1="20" y1="45" x2="36" y2="45" stroke="rgba(56,189,248,0.85)" stroke-width="2"/>
    <line x1="54" y1="45" x2="70" y2="45" stroke="rgba(56,189,248,0.85)" stroke-width="2"/>
    <line x1="45" y1="20" x2="45" y2="36" stroke="rgba(56,189,248,0.85)" stroke-width="2"/>
    <line x1="45" y1="54" x2="45" y2="70" stroke="rgba(56,189,248,0.85)" stroke-width="2"/>
    <circle cx="45" cy="45" r="2.5" fill="#38bdf8"/>
  </svg>
  <div class="gimbal-box">
    <div class="tlbl">GIMBAL</div>
    <div id="gmb_val">-15°</div>
    <div class="gimbal-bar"><div class="gimbal-dot" id="gmb_dot" style="top:32px"></div></div>
  </div>
  <div id="hud">
    <div class="topbar">
      <div class="group">
        <div class="pill cy" id="p_drone">DJI DRONE</div>
        <div class="pill" id="p_mode">NORMAL</div>
        <div class="pill" id="p_state">GROUNDED</div>
        <div class="pill err" id="p_rec" style="display:none">● REC</div>
      </div>
      <div class="group">
        <div class="pill" id="p_rtk">RTK FIX</div>
        <div class="pill" id="p_sig">SIG 100%</div>
        <div class="pill" id="p_batt">100%</div>
        <div class="pill cy" id="p_perf">-- FPS</div>
        <button class="cbtn" onclick="document.documentElement.requestFullscreen?.()">⛶</button>
      </div>
    </div>
    <div id="alert">ALERTE</div>
    <div class="botbar">
      <div class="map-card">
        <canvas id="radar" width="136" height="136"></canvas>
      </div>
      <div class="cam-btns">
        <button class="cbtn act" id="b_wide" onclick="sendCmd('cam=wide')">WIDE</button>
        <button class="cbtn" id="b_zoom" onclick="sendCmd('cam=zoom')">ZOOM</button>
        <button class="cbtn" id="b_ir" onclick="sendCmd('cam=thermal')" style="display:none">THERMAL</button>
      </div>
      <div class="telem-card">
        <div><div class="tlbl">ALT (AGL)</div><div class="tval" id="t_alt">0.0 m</div></div>
        <div><div class="tlbl">DIST HOME</div><div class="tval" id="t_dist">0.0 m</div></div>
        <div><div class="tlbl">H.SPD</div><div class="tval" id="t_hspd">0.0 m/s</div></div>
        <div><div class="tlbl">V.SPD</div><div class="tval" id="t_vspd">0.0 m/s</div></div>
      </div>
    </div>
  </div>
<script>
function sendCmd(q) { fetch('/cmd?' + q).catch(()=>{}); }
function drawRadar(t) {
  const cv = document.getElementById('radar');
  const ctx = cv.getContext('2d');
  const w = cv.width, h = cv.height, cx = w/2, cy = h/2;
  ctx.clearRect(0,0,w,h);
  ctx.fillStyle = '#071019'; ctx.fillRect(0,0,w,h);
  ctx.strokeStyle = 'rgba(56,189,248,0.22)'; ctx.lineWidth = 1;
  [24,46,64].forEach(r => { ctx.beginPath(); ctx.arc(cx,cy,r,0,Math.PI*2); ctx.stroke(); });
  // Home H
  const sc = 0.25;
  const dx = (t.x || 0) * sc, dz = (t.z || 0) * sc;
  const px = Math.max(8, Math.min(w-8, cx + dx));
  const py = Math.max(8, Math.min(h-8, cy + dz));
  ctx.fillStyle = '#f59e0b'; ctx.beginPath(); ctx.arc(cx, cy, 4, 0, Math.PI*2); ctx.fill();
  // Drone arrow
  const yaw = -(t.yaw || 0);
  ctx.save(); ctx.translate(px, py); ctx.rotate(yaw);
  ctx.fillStyle = '#38bdf8';
  ctx.beginPath(); ctx.moveTo(0,-8); ctx.lineTo(6,7); ctx.lineTo(0,3); ctx.lineTo(-6,7); ctx.closePath(); ctx.fill();
  ctx.restore();
}
setInterval(async () => {
  try {
    const [tr, hr] = await Promise.all([fetch('/telemetry.json'), fetch('/health')]);
    const t = await tr.json();
    const h = await hr.json();
    document.getElementById('p_drone').textContent = (t.drone || 'DJI').toUpperCase();
    document.getElementById('p_mode').textContent = (t.mode || 'NORMAL').toUpperCase();
    document.getElementById('p_state').textContent = (t.state || 'GROUNDED').toUpperCase();
    document.getElementById('p_rec').style.display = t.rec ? 'inline-flex' : 'none';
    const rtkEl = document.getElementById('p_rtk');
    rtkEl.textContent = (t.rtk || 'RTK FIX') + ' (' + (t.sats || 18) + ')';
    rtkEl.className = 'pill ' + ((t.rtk || '').includes('FIX') ? 'ok' : 'warn');
    const sigEl = document.getElementById('p_sig');
    sigEl.textContent = 'SIG ' + (t.sig ?? 100) + '%';
    sigEl.className = 'pill ' + ((t.sig ?? 100) > 35 ? 'ok' : 'err');
    const batEl = document.getElementById('p_batt');
    batEl.textContent = Math.round(t.batt ?? 100) + '% ' + (t.volt ?? 24.0).toFixed(1) + 'V';
    batEl.className = 'pill ' + ((t.batt ?? 100) > 25 ? 'ok' : 'err');
    document.getElementById('p_perf').textContent = (h.fps || 0) + ' FPS · ' + Math.round(h.latency_ms || 0) + ' ms';
    document.getElementById('t_alt').textContent = (t.alt || 0).toFixed(1) + ' m';
    document.getElementById('t_dist').textContent = (t.dist || 0).toFixed(1) + ' m';
    document.getElementById('t_hspd').textContent = (t.hspd || 0).toFixed(1) + ' m/s';
    document.getElementById('t_vspd').textContent = (t.vspd || 0).toFixed(1) + ' m/s';
    const gp = t.gimbal ?? -15;
    document.getElementById('gmb_val').textContent = Math.round(gp) + '°';
    const normG = Math.max(0, Math.min(1, (30 - gp) / 120));
    document.getElementById('gmb_dot').style.top = Math.round(normG * 76) + 'px';
    document.getElementById('b_ir').style.display = t.has_thermal ? 'inline-block' : 'none';
    ['wide','zoom','thermal'].forEach(cm => {
      const id = cm === 'thermal' ? 'b_ir' : 'b_' + cm;
      document.getElementById(id).classList.toggle('act', t.cam_mode === cm);
    });
    const al = document.getElementById('alert');
    if (t.alert && t.alert.length > 0) { al.style.display = 'block'; al.textContent = t.alert; }
    else { al.style.display = 'none'; }
    drawRadar(t);
  } catch(e) {}
}, 200);
</script>
</body>
</html>"""
