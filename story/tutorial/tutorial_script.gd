class_name TutorialScript
## Lo que se dice en el tutorial, como datos (ver TutorialDirector): cada línea
## es [quién (Cast), texto]. En el texto, [jump], [turbo], [drift], [steer],
## [dive] y [look_back] son el ícono de ese control, y *así* va resaltado (ver
## DialogueBox).
##
## Cada lección: lo que se dice al empezar ("lines"), el objetivo ("goal"),
## cuántas veces ("need"), qué control se suma a la guía ("learn"), cuánto se
## espera como mucho ("timeout", s), lo que se dice al cumplirlo ("done") y si
## se acabó el tiempo ("late"). Las demás claves son líneas sueltas que usa el
## director en momentos puntuales de esa lección.

const L := &"viejo_lobo"
const M := &"muneco"

## Antes de largar (y en la cuenta regresiva).
const INTRO := [
	[L, "¡Epa! Yo soy el Viejo Lobo. Corro estas olas desde antes de que tuvieran nombre."],
	[L, "Hoy te enseño a correr. Vos surfeá: yo te voy diciendo."],
]
const COUNTDOWN := [
	[L, "Cuando diga *¡YA!*, la tabla arranca sola."],
]

## La primera vez que se cae (en cualquier lección) y cuando se levanta.
const FELL := [L, "¡Al agua! Apretá [jump] rápido, muchas veces: así te subís."]
const STOOD_UP := [L, "Eso. Cuanto más rápido apretás, antes volvés."]
## Si nunca se cayó, se lo cuenta igual al final.
const FALL_TIP := [L, "Ah, y si te caés: [jump] rápido, muchas veces, y volvés a la tabla."]
const WRONG_WAY := [L, "¡Para el otro lado! Pegá la vuelta."]

const LESSONS := {
	&"steer": {
		"lines": [[L, "La tabla acelera sola. Vos solo doblás con [steer]."]],
		"goal": "Doblá a los dos lados",
		"need": 2,
		"learn": &"steer",
		"timeout": 20.0,
		"done": [[L, "¡Eso! Ahora seguime."]],
		"late": [[L, "Bien. Seguime."]],
	},
	&"rings": {
		"lines": [
			[L, "¿Ves esos aros? Pasá por adentro, como yo."],
			[L, "Cada aro te carga *nitro*: mirá la barra de abajo a la izquierda."],
		],
		"goal": "Pasá por los aros",
		"need": 3,
		"timeout": 80.0,
		"charge": [L, "Cada tercio de la barra es una carga de turbo. Guardalas, ya te enseño a usarlas."],
		"done": [[L, "¡Tres de tres! Buen ojo."]],
		"late": [[L, "Ya vas a agarrar más. Siempre que puedas, pasá por los aros."]],
	},
	&"rocks": {
		"lines": [
			[L, "Ojo con las rocas: si chocás, te caés al agua."],
			[L, "Doblá antes, apenas las veas venir."],
		],
		"goal": "Pasá rocas sin chocar",
		"need": 2,
		"timeout": 75.0,
		"crash": [L, "Doblá antes, cuando la veas venir. ¡Otra vez!"],
		"done": [[L, "Limpito. Así se hace."]],
		"late": [[L, "Las rocas no se mueven: mirá lejos y doblá con tiempo."]],
	},
	&"pop": {
		"lines": [
			[L, "Ahí viene una ola. Subila derecho, sin miedo."],
			[L, "Arriba de todo, justo en la cresta, tocá [jump]: es el *pop*. Te tira mucho más alto."],
		],
		"goal": "Hacé el pop en la ola",
		"need": 2,
		"learn": &"jump",
		"timeout": 100.0,
		"miss": [L, "Casi. Tocá [jump] cuando la ola te esté levantando."],
		"done": [[L, "¡Volaste! Así se usan las olas."]],
		"late": [[L, "Ya le vas a agarrar la mano: el pop es justo cuando la ola te levanta."]],
	},
	&"tricks": {
		"lines": [
			[L, "En el aire, mantené [jump]: la tabla gira."],
			[L, "Cada vuelta completa hace *cling*. Soltá justo ahí y aterrizás limpio: ¡te da nitro!"],
		],
		"goal": "Hacé un truco limpio",
		"need": 2,
		"timeout": 130.0,
		"sloppy": [L, "Soltaste a destiempo y caíste desequilibrado. Soltá en el *cling*."],
		"failed": [L, "Si tocás el agua girando, te caés. Soltá antes de bajar."],
		"done": [[L, "¡Qué truco! Así se junta nitro de verdad."]],
		"late": [[L, "Practicalo después: soltá en el cling y nunca toques el agua girando."]],
	},
	&"turbo": {
		"lines": [[L, "Ahora gastemos ese nitro: tocá [turbo] y salís disparado."]],
		"goal": "Usá el turbo",
		"need": 1,
		"learn": &"turbo",
		"timeout": 45.0,
		"gift": [L, "Tomá, te presto una carga."],
		"done": [[L, "¡Fiuuu! Cada toque gasta una carga."]],
		"late": [],
	},
	&"turbo_wave": {
		"lines": [[L, "El mejor momento para el turbo: justo antes de una ola. Mirame."]],
		"goal": "Turbo justo antes de la ola",
		"need": 1,
		"timeout": 90.0,
		"done": [[L, "¡Eso es volar! Turbo y ola: la mejor combinación."]],
		"late": [[L, "Turbo justo antes de la ola: probalo cuando puedas."]],
	},
	&"dive": {
		"lines": [[L, "Volando no acelerás. Con [dive] bajás rápido y seguís."]],
		"goal": "Caé rápido en un salto",
		"need": 1,
		"learn": &"dive",
		"timeout": 70.0,
		"done": [[L, "Bien. Al agua rápido, a seguir corriendo."]],
		"late": [[L, "Acordate: [dive] en el aire te baja rápido."]],
	},
	&"drift": {
		"lines": [
			[M, "¡Hola! ¡Hola! Soy el Muñeco de pruebas."],
			[L, "No siente nada. Es perfecto para practicar."],
			[L, "Pasalo, y cuando lo tengas justo atrás, derrapá con [drift]: el agua que tirás lo voltea."],
		],
		"goal": "Tirá al muñeco",
		"need": 1,
		"learn": &"drift",
		"timeout": 110.0,
		"again": [L, "Otra vez: pasalo y, cuando quede atrás tuyo, [drift]."],
		"done": [[M, "¡Auch!"], [L, "¡Pobre! Así se tira a los que vienen pegados atrás tuyo."]],
		"late": [[L, "El derrape voltea al que viene atrás. Ya lo vas a usar."]],
	},
	&"dodge": {
		"lines": [[L, "Ahora al revés. Si derrapo delante tuyo... ¡salite de atrás!"]],
		"goal": "Esquivá el derrape",
		"need": 1,
		"timeout": 40.0,
		"hit": [L, "¿Viste? Nunca te quedes justo atrás de uno que derrapa."],
		"done": [[L, "¡Bien esquivado!"]],
		"late": [],
	},
	&"slipstream": {
		"lines": [[L, "Pegate atrás mío: el *rebufo* te chupa y vas más rápido."]],
		"goal": "Ponete en el rebufo",
		"need": 1,
		"timeout": 60.0,
		"done": [[L, "¿Sentís cómo tira?"]],
		"late": [[L, "Justo atrás de alguien, el agua te lleva: es el rebufo."]],
	},
	&"overtake": {
		"lines": [[L, "Ahora salí al costado y pasame."]],
		"goal": "Pasá al Viejo Lobo",
		"need": 1,
		"timeout": 60.0,
		"done": [[L, "¡Me pasaste! Rebufo y al costado: así se pasa."]],
		"late": [[L, "Rebufo y, cuando estés cerca, al costado. Así se pasa."]],
	},
	&"race_info": {
		"lines": [
			[L, "Arriba a la izquierda, el mapa: ahí ves dónde va cada uno."],
			[L, "Abajo a la derecha, tu puesto en la carrera."],
			[L, "Si alguna vez dice *¡Al revés!*, diste la vuelta: volvé para el otro lado."],
			[L, "Y con [look_back] mirás quién viene atrás."],
		],
		"goal": "Mirá para atrás",
		"need": 1,
		"learn": &"look_back",
		"timeout": 50.0,
		"done": [[L, "Siempre conviene saber quién te persigue."]],
		"late": [],
	},
	&"final": {
		"lines": [
			[L, "Bueno, basta de charla. Una vuelta, vos y yo."],
			[L, "La carrera arranca cuando crucemos la meta. ¡Preparate!"],
		],
		"goal": "Llegá a la meta",
		"need": 1,
		"timeout": INF,
		"go": [L, "¡Ahora sí! ¡Vamos!"],
		"race_goal": "Ganale al Viejo Lobo",
		"win": [[L, "¡Me ganaste! Ya estás para correr con cualquiera."], [L, "Nos vemos en las carreras."]],
		"lose": [[L, "Te gané... por ahora."], [L, "Ya sabés todo lo que hay que saber. ¡A correr!"]],
		"done": [],
		"late": [],
	},
}

## Las lecciones, en orden.
const ORDER: Array[StringName] = [
	&"steer", &"rings", &"rocks", &"pop", &"tricks", &"turbo", &"turbo_wave", &"dive", &"drift", &"dodge",
	&"slipstream", &"overtake", &"race_info", &"final",
]
