extends Node
## Canal en tiempo real de la mesa (Supabase Realtime, mensajes "broadcast").
## Todos los de la campaña se unen al mismo canal y se mandan los movimientos, tiradas y mensajes.

signal recibido(evento: String, datos: Dictionary)
signal estado_cambiado(conectado: bool)

var _ws := WebSocketPeer.new()
var _tema := ""
var _ref := 0
var _latido := 0.0
var _reintento := 0.0
var _unido := false
var _pedido := false
var _cola: Array = []
## Medidas para Ajustes > Información técnica.
var latencia_ms: float = -1.0           ## ida y vuelta con el canal (latido de Phoenix), -1 si aún no se midió
var recibidos: int = 0
var enviados: int = 0
var reconexiones: int = 0
var msg_por_s: float = 0.0
var _ref_medida := ""
var _t_medida := 0
var _cont_s := 0
var _t_s := 0.0
var medir_cada: float = 0.0             ## > 0: mide la latencia cada tantos segundos


func conectar(canal: String) -> void:
	if Sesion.demo:
		return
	_tema = "realtime:" + canal
	_abrir()


func _abrir() -> void:
	_unido = false
	_pedido = false
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	var dir := Sesion.url.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=" + Sesion.clave.uri_encode() + "&vsn=1.0.0"
	_ws.connect_to_url(dir)


## Manda un latido y mide cuánto tarda la respuesta del servidor.
func medir_latencia() -> void:
	if not _unido:
		return
	_ref_medida = _siguiente()
	_t_medida = Time.get_ticks_usec()
	_ws.send_text(JSON.stringify({"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": _ref_medida}))


func enviar(evento: String, datos: Dictionary) -> void:
	enviados += 1
	var msg := {"topic": _tema, "event": "broadcast", "payload": {"type": "broadcast", "event": evento, "payload": datos}, "ref": _siguiente()}
	if _unido:
		_ws.send_text(JSON.stringify(msg))
	else:
		_cola.append(msg)


func conectado() -> bool:
	return _unido


func _siguiente() -> String:
	_ref += 1
	return str(_ref)


func _process(delta: float) -> void:
	if _tema == "":
		return
	_ws.poll()
	_t_s += delta
	if _t_s >= 1.0:
		msg_por_s = float(_cont_s) / _t_s
		_cont_s = 0
		_t_s = 0.0
		if medir_cada > 0.0 and fmod(Time.get_ticks_msec() / 1000.0, medir_cada) < 1.0:
			medir_latencia()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _pedido:
			_pedido = true
			var unirse := {
				"topic": _tema, "event": "phx_join", "ref": _siguiente(),
				"payload": {
					"config": {"broadcast": {"self": false, "ack": false}, "presence": {"key": str(Sesion.usuario.get("id", ""))}, "private": false},
					"access_token": Sesion.token,
				},
			}
			_ws.send_text(JSON.stringify(unirse))
		while _ws.get_available_packet_count() > 0:
			_leer(_ws.get_packet().get_string_from_utf8())
		_latido += delta
		if _latido > 25.0:
			_latido = 0.0
			_ws.send_text(JSON.stringify({"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": _siguiente()}))
	elif st == WebSocketPeer.STATE_CLOSED:
		if _unido or _pedido:
			_unido = false
			_pedido = false
			estado_cambiado.emit(false)
		_reintento += delta
		if _reintento > 3.0:
			_reintento = 0.0
			reconexiones += 1
			_abrir()


func _leer(texto: String) -> void:
	var m = JSON.parse_string(texto)
	if typeof(m) != TYPE_DICTIONARY:
		return
	var ev := str(m.get("event", ""))
	_cont_s += 1
	if ev == "phx_reply" and _ref_medida != "" and str(m.get("ref", "")) == _ref_medida:
		latencia_ms = float(Time.get_ticks_usec() - _t_medida) / 1000.0
		_ref_medida = ""
	if ev == "phx_reply" and str(m.get("topic", "")) == _tema and not _unido:
		var p: Dictionary = m.get("payload", {})
		if str(p.get("status", "")) == "ok":
			_unido = true
			estado_cambiado.emit(true)
			for c in _cola:
				_ws.send_text(JSON.stringify(c))
			_cola.clear()
	elif ev == "broadcast":
		recibidos += 1
		var p: Dictionary = m.get("payload", {})
		var datos = p.get("payload", {})
		if typeof(datos) == TYPE_DICTIONARY:
			recibido.emit(str(p.get("event", "")), datos)
