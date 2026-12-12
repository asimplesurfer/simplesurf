extends SceneTree
## Capturas del tutorial: el saludo (subtítulos con la cara del Viejo Lobo y
## abajo empezar / saltear), la primera lección (objetivo, guía de controles,
## el maestro adelante con su botón arriba), el aro de los trucos, el muñeco
## de pruebas, la vuelta final, y el maestro de costado hablando.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720
##        --fixed-fps 60 --script res://tools/shot_tutorial.gd -- carpeta
##
## Los pasos están en shot_tutorial_steps.gd: se cargan después de main.tscn
## (un script suelto que nombra RaceManager no compila: "Could not resolve
## class GameSession", por cómo se cargan las clases que se nombran entre sí).


func _initialize() -> void:
	load("res://main.tscn")
	root.add_child.call_deferred((load("res://tools/shot_tutorial_steps.gd") as GDScript).new())
