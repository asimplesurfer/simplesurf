class_name Cast
## Los personajes de la historia: quiénes hablan en los diálogos (ver
## DialogueBox) y corren en los modos con historia (el tutorial, y después
## otras carreras). No son estilos del creador (CharacterData.PRESETS): no
## aparecen en el menú ni como bots de las carreras.
##
## Cada uno: nombre, color del nombre en los subtítulos, voz (cuánto más agudo
## o grave suenan sus pititos) y cómo se ve (los campos de CharacterData).
## `PLAYER` es la persona que juega: se ve como su surfista.

const VIEJO_LOBO := &"viejo_lobo"
const DUMMY := &"muneco"
const PLAYER := &"player"

const PEOPLE := {
	&"viejo_lobo": {
		"name": "Viejo Lobo",
		"color": Color("ffc94d"),
		# Voz grave y pausada.
		"pitch": 0.72,
		"rate": 0.85,
		"look": {
			"skin": 1, "head": 0, "build": 0, "eyes": 3, "nose": 2, "mouth": 14, "extra": 13, "ears": 1,
			"neck": 11, "hat": 14, "hat_color": 3, "glasses": 15, "top": 4, "top_color": 3, "top_color2": 0,
			"bottom": 0, "shorts": 3, "weight": 0.5, "board": 0, "board_design": 16, "board_design_color": 5,
			"hair": 28, "hair_color": 4, "wrists": 1,
		},
	},
	&"muneco": {
		"name": "Muñeco de pruebas",
		"color": Color("ffe14d"),
		"pitch": 1.5,
		"rate": 1.2,
		# Como los muñecos de los choques: pelado, amarillo y negro, con cuadros.
		"look": {
			"skin": 0, "head": 0, "build": 0, "hair": 0, "eyes": 0, "nose": 0, "mouth": 0, "ears": 0,
			"extra": 0, "glasses": 0, "neck": 0, "hat": 12, "hat_color": 10, "top": 3, "top_color": 2,
			"top_color2": 10, "bottom": 0, "shorts": 5, "shorts_pattern": 7, "shorts_pattern_color": 2,
			"shorts_pattern_color2": 10, "board": 7, "board_design": 7, "board_design_color": 2,
			"board_design_color2": 10, "weight": 0.2, "wrists": 0,
		},
	},
	&"player": {
		"name": "Vos",
		"color": Color("7fe0ff"),
		"pitch": 1.15,
		"rate": 1.0,
	},
}


static func has(who: StringName) -> bool:
	return PEOPLE.has(who)


## Cómo se ve `who` (un personaje nuevo cada vez: se puede tocar sin miedo).
## La persona que juega, como su surfista de J1.
static func character(who: StringName) -> CharacterData:
	if who == PLAYER or not PEOPLE.has(who):
		return GameSettings.character_for(0)
	return CharacterData.from_dict(PEOPLE[who].get("look", {}))


static func display_name(who: StringName) -> String:
	return str(PEOPLE.get(who, {}).get("name", String(who)))


static func color(who: StringName) -> Color:
	return PEOPLE.get(who, {}).get("color", Color.WHITE)


## Qué tan agudos suenan sus pititos (1 = normal).
static func pitch(who: StringName) -> float:
	return float(PEOPLE.get(who, {}).get("pitch", 1.0))


## Qué tan rápido habla (1 = normal).
static func rate(who: StringName) -> float:
	return float(PEOPLE.get(who, {}).get("rate", 1.0))
