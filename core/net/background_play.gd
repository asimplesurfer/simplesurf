class_name BackgroundPlay
extends RefCounted
## Online en la web: que el juego siga andando con la pestaña escondida.
##
## Con la pestaña escondida (otra pestaña adelante, la ventana minimizada) el
## navegador deja de darle cuadros al juego (requestAnimationFrame, con el que
## el motor pide cada cuadro, no avisa más) y todo se congela: el surfista de
## esa compu, su cuenta regresiva y, si es la de quien armó la partida, los
## bots. Para las otras compus quedaban quietos.
##
## Mientras se está en una partida online (en la sala o corriendo), esto
## envuelve ese pedido de cuadros: con la pestaña a la vista sigue igual (el
## cuadro de siempre); escondida, el cuadro lo da un reloj que corre en un
## Worker (los relojes de los Workers el navegador no los frena como los de la
## página), unas 60 veces por segundo. Mientras está escondida el juego no se
## dibuja (no se ve y así no gasta de más). En los otros modos no se usa: ahí,
## escondida, se frena como siempre.
##
## Si la pestaña queda escondida mucho rato o la compu ahorra energía, el
## navegador puede congelarla igual: eso no se puede evitar desde la página.

## Cada cuánto se fija si la pestaña está escondida (s).
const CHECK_EVERY := 0.25
## Cada cuánto da un cuadro el reloj del Worker con la pestaña escondida (ms).
const TICK_MS := 16

## Se instala una vez en la página: window.simpleSurfBackground.set(true / false).
const PAGE_JS := """
(function () {
	if (window.simpleSurfBackground) return;
	const realFrame = window.requestAnimationFrame.bind(window);
	const state = { on: false, pending: [], ticks: 0 };
	let worker = null;
	function flush() {
		if (!state.on || !document.hidden || state.pending.length === 0) return;
		const list = state.pending;
		state.pending = [];
		state.ticks += 1;
		const now = performance.now();
		for (const f of list) f(now);
	}
	function sync() {
		if (!worker && state.on) {
			try {
				const src = "let t = null; onmessage = (e) => { clearInterval(t); t = null;"
					+ " if (e.data > 0) t = setInterval(() => postMessage(0), e.data); };";
				worker = new Worker(URL.createObjectURL(new Blob([src], { type: "text/javascript" })));
				worker.onmessage = flush;
			} catch (e) {
				worker = null;
			}
		}
		if (worker) worker.postMessage(state.on && document.hidden ? %d : 0);
	}
	// El que llegue primero: el cuadro del navegador (a la vista) o el del reloj (escondida).
	window.requestAnimationFrame = function (f) {
		if (!state.on) return realFrame(f);
		let done = false;
		const once = (t) => { if (!done) { done = true; f(t); } };
		state.pending.push(once);
		return realFrame((t) => {
			const i = state.pending.indexOf(once);
			if (i >= 0) state.pending.splice(i, 1);
			once(t);
		});
	};
	document.addEventListener("visibilitychange", sync);
	window.simpleSurfBackground = {
		set(on) { state.on = !!on; sync(); },
		get on() { return state.on; },
		get ticks() { return state.ticks; },
	};
})();
"""

static var _on: bool = false
static var _installed: bool = false
static var _hidden: bool = false
static var _check: float = 0.0


## Prende (en una partida online) o apaga el andar con la pestaña escondida.
## Se llama en cada cuadro: de a ratos se fija si la pestaña está escondida
## (y ahí no dibuja). Fuera de la web no hace nada.
static func update(active: bool, delta: float) -> void:
	if not OS.has_feature("web"):
		return
	if active != _on:
		_on = active
		if not _installed:
			_installed = true
			JavaScriptBridge.eval(PAGE_JS % TICK_MS, true)
		JavaScriptBridge.eval("window.simpleSurfBackground && window.simpleSurfBackground.set(%s)" % str(active).to_lower(), true)
		_check = 0.0
		if not active:
			_set_hidden(false)
	if not _on:
		return
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		_set_hidden(bool(JavaScriptBridge.eval("document.hidden", true)))


## Escondida: no se dibuja (el juego sigue).
static func _set_hidden(hidden: bool) -> void:
	if hidden == _hidden:
		return
	_hidden = hidden
	RenderingServer.render_loop_enabled = not hidden


## Está andando (para los tests y las pruebas en el navegador).
static func is_on() -> bool:
	return _on
