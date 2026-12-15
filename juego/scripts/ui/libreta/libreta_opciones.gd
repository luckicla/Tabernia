class_name LibretaOpciones
extends RefCounted
## Estado de las herramientas de la libreta (compartido por las dos paginas visibles y la barra).

signal cambiada(clave: String)

var herramienta := "seleccionar"
var color := "#2b1b0e"
var grosor := 3.0
var opacidad := 1.0
var tam_texto := 20
var negrita := false
var cursiva := false
var estilo := "normal"      ## normal | titulo | subtitulo | lista | numerada
var relleno := false
var iman := true
var sello := "calavera_necrotica"
var reloj_n := 6
var color_casilla := "#7a1f22"


func poner(clave: String, valor: Variant) -> void:
	set(clave, valor)
	cambiada.emit(clave)
