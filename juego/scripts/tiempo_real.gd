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


func enviar(evento: String, datos: Dictionary) -> void:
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
			_abrir()


func _leer(texto: String) -> void:
	var m = JSON.parse_string(texto)
	if typeof(m) != TYPE_DICTIONARY:
		return
	var ev := str(m.get("event", ""))
	if ev == "phx_reply" and str(m.get("topic", "")) == _tema and not _unido:
		var p: Dictionary = m.get("payload", {})
		if str(p.get("status", "")) == "ok":
			_unido = true
			estado_cambiado.emit(true)
			for c in _cola:
				_ws.send_text(JSON.stringify(c))
			_cola.clear()
	elif ev == "broadcast":
		var p: Dictionary = m.get("payload", {})
		var datos = p.get("payload", {})
		if typeof(datos) == TYPE_DICTIONARY:
			recibido.emit(str(p.get("event", "")), datos)
