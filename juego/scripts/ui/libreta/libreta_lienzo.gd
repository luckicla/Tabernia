class_name LibretaLienzo
extends Node2D
## Nodo que se dibuja dentro del SubViewport de cada pagina. En modo "completo" repinta todo el contenido; en
## "incremental" solo lo que se haya anadido (el SubViewport no se borra entre pasadas). En modo "exportar" pinta
## tambien el fondo (para guardar la pagina como PNG).

const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")

var pagina: Dictionary = {}
var contexto: Dictionary = {}
var modo := "completo"
var extras: Array = []        ## [[lista, elemento], ...]
var con_fondo := false


var ultimo_ms := 0.0


func _draw() -> void:
	if pagina.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var tipo := str(pagina.get("tipo_pagina", "lisa"))
	if con_fondo:
		D.dibujar_fondo(self, tipo)
	if modo == "completo":
		D.dibujar_contenido(self, pagina["datos"], tipo, contexto)
	else:
		for x in extras:
			D.dibujar_elemento(self, str(x[0]), x[1], tipo, contexto)
	if modo == "completo":
		ultimo_ms = float(Time.get_ticks_usec() - t0) / 1000.0
