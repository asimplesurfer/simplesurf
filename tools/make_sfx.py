"""Genera los efectos de sonido del juego (síntesis simple, estilo arcade).

Uso:  python3 tools/make_sfx.py         (todos)
      python3 tools/make_sfx.py voz     (solo las voces de los diálogos)
Escribe los .wav en assets/audio/sfx/. Mono, 16 bits, 22050 Hz.
Los sonidos que terminan en _loop se pueden repetir sin cortes.
"""
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx")
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(SR * seconds)) / SR


def env(n, attack=0.005, decay=None, curve=4.0):
    """Ataque rápido y caída exponencial hasta el final."""
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0.0, 1.0)
    total = n / SR
    d = np.exp(-curve * x / (decay or total))
    return a * d


def lowpass(x, cutoff):
    """Pasa-bajos de un polo; cutoff puede variar en el tiempo (array)."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        k = 1.0 - np.exp(-2.0 * np.pi * cutoff[i] / SR)
        acc += k * (x[i] - acc)
        y[i] = acc
    return y


def bandpass(x, center, q=4.0):
    """Filtro de estado variable (pasa-banda) con centro que puede variar."""
    center = np.broadcast_to(np.asarray(center, dtype=float), x.shape)
    low = band = 0.0
    y = np.zeros_like(x)
    damp = 1.0 / q
    for i in range(len(x)):
        f = 2.0 * np.sin(np.pi * min(center[i], SR / 4) / SR)
        high = x[i] - low - damp * band
        band += f * high
        low += f * band
        y[i] = band
    return y


def sweep(f0, f1, seconds, shape="sine"):
    tt = t(seconds)
    freq = f0 * (f1 / f0) ** (tt / seconds)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    if shape == "square":
        return np.sign(np.sin(phase)) * 0.6
    if shape == "tri":
        return 2 / np.pi * np.arcsin(np.sin(phase))
    return np.sin(phase)


def tone(freq, seconds, harmonics=(1.0, 0.3, 0.1)):
    tt = t(seconds)
    s = sum(a * np.sin(2 * np.pi * freq * (i + 1) * tt) for i, a in enumerate(harmonics))
    return s / sum(harmonics)


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(SR * seconds))


def concat(*parts):
    return np.concatenate(parts)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def seamless(x, fade=0.08):
    """Para loops: mezcla el final con el principio para que no haga clic."""
    n = int(SR * fade)
    head, body, tail = x[:n], x[n:-n], x[-n:]
    ramp = np.linspace(0.0, 1.0, n)
    return concat(body, tail * (1 - ramp) + head * ramp)


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=float)
    peak = np.max(np.abs(x)) or 1.0
    x = x / peak * gain
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f} s")


def splash(seconds=0.7, bright=3500.0, thump=True):
    n = noise(seconds)
    cutoff = bright * np.exp(-3.0 * t(seconds) / seconds) + 300
    s = lowpass(n, cutoff) * env(len(n), 0.004, seconds * 0.6)
    if thump:
        s = mix(s, 0.5 * sweep(140, 60, 0.25) * env(int(SR * 0.25), 0.002))
    return s


def cling(freq=1318.5, seconds=0.22):
    """Campanita: parciales casi armónicos (uno corrido, metálico) que se
    apagan rápido; los agudos, más rápido."""
    n = int(SR * seconds)
    tt = t(seconds)
    parts = ((1.0, 1.0, 1.0), (2.0, 0.35, 1.6), (3.0, 0.15, 2.2), (4.16, 0.12, 3.0))
    s = sum(a * np.sin(2 * np.pi * freq * k * tt) * np.exp(-5.0 * d * tt / seconds) for k, a, d in parts)
    return s * env(n, 0.001, seconds, 1.0)


def main():
    os.makedirs(OUT, exist_ok=True)
    # Caer al agua.
    save("splash", splash(0.75))
    # Atravesar una ola que rompe: chapuzón grande que barre.
    big = noise(1.0)
    big = bandpass(big, 400 + 2600 * np.exp(-2.5 * t(1.0)), q=1.2) * env(len(big), 0.01, 0.8, 3.0)
    save("wave_punch", mix(big, 0.7 * splash(0.9, 5000)))
    # Pop: "bloop" que sube + salpicada chica.
    save("pop", mix(sweep(260, 950, 0.14) * env(int(SR * 0.14), 0.002), 0.35 * splash(0.3, 4000, False)))
    # Saltito.
    save("hop", sweep(240, 480, 0.09, "tri") * env(int(SR * 0.09), 0.002) * 0.7)
    # Aterrizar en el agua.
    save("land", splash(0.3, 2500, True), 0.7)
    # Turbo: soplido que sube + zumbido.
    w = noise(0.9)
    whoosh = bandpass(w, 300 + 2500 * (t(0.9) / 0.9) ** 1.5, q=3.0) * env(len(w), 0.05, 0.9, 2.0)
    buzz = 0.25 * sweep(110, 330, 0.9, "square") * env(int(SR * 0.9), 0.02, 0.9, 2.5)
    save("turbo", mix(whoosh, lowpass(buzz, 1500)))
    # Círculo de velocidad: tres notas brillantes.
    notes = [tone(f, 0.12, (1.0, 0.4, 0.2)) * env(int(SR * 0.12), 0.003, 0.12) for f in (880, 1320, 1760)]
    save("ring", concat(*notes, np.zeros(int(SR * 0.05))), 0.7)
    # Truco logrado: dos notas que suben.
    ok = [tone(f, 0.15, (1.0, 0.5, 0.25)) * env(int(SR * 0.15), 0.003, 0.15) for f in (659, 988)]
    save("trick_ok", concat(*ok), 0.7)
    # Cada tiempo de truco completo (x1, x2...): "cling" corto y brillante
    # (campanita). El juego le sube el tono con cada x.
    save("trick_tick", cling(), 0.7)
    # Truco fallido: "wah" que baja.
    wah = sweep(420, 140, 0.5, "tri") * env(int(SR * 0.5), 0.01, 0.5, 1.5)
    save("trick_fail", lowpass(wah, 1800), 0.8)
    # Choque con una roca: golpe seco.
    thud = sweep(110, 45, 0.35) * env(int(SR * 0.35), 0.001, 0.35, 5.0)
    crack = lowpass(noise(0.12), 2000) * env(int(SR * 0.12), 0.001, 0.12, 6.0)
    save("crash", mix(thud, 0.6 * crack))
    # Tirar a alguien con el derrape: "bonk" cartoon.
    save("bonk", sweep(620, 180, 0.22, "tri") * env(int(SR * 0.22), 0.002, 0.22, 2.0), 0.8)
    # Spamear para subirse: toquecito.
    save("mash", tone(1250, 0.035, (1.0,)) * env(int(SR * 0.035), 0.001, 0.035, 5.0), 0.5)
    # Cuenta regresiva y largada.
    save("beep", tone(660, 0.16, (1.0, 0.3)) * env(int(SR * 0.16), 0.003, 0.16, 2.0), 0.7)
    save("go", tone(990, 0.45, (1.0, 0.4, 0.15)) * env(int(SR * 0.45), 0.003, 0.45, 2.0), 0.8)
    # Nueva vuelta.
    lap = [tone(f, 0.13, (1.0, 0.3)) * env(int(SR * 0.13), 0.003, 0.13) for f in (880, 1175)]
    save("lap", concat(*lap), 0.7)
    # Llegada: fanfarria corta.
    fan = [tone(f, d, (1.0, 0.5, 0.25)) * env(int(SR * d), 0.004, d, 2.0)
           for f, d in ((523, 0.12), (659, 0.12), (784, 0.12), (1047, 0.45))]
    save("finish", concat(*fan), 0.8)
    # Derrape (loop): siseo de agua.
    d = noise(1.2)
    save("drift_loop", seamless(bandpass(d, 1800, q=0.8) + 0.3 * lowpass(d, 600)), 0.6)
    # Mar de fondo (loop): olas suaves que van y vienen.
    length = 6.0
    o = lowpass(noise(length), 500)
    swell = 0.55 + 0.45 * np.sin(2 * np.pi * t(length) / (length / 2)) ** 2
    save("ocean_loop", seamless(o * swell, 0.4), 0.5)
    # Trueno a lo lejos: chasquido apagado y retumbe grave que va y viene.
    length = 3.5
    crack = lowpass(noise(0.4), 1800) * env(int(SR * 0.4), 0.003, 0.4, 4.0)
    r = lowpass(noise(length), 140 + 260 * np.exp(-1.5 * t(length)))
    roll = 0.6 + 0.4 * np.sin(2 * np.pi * t(length) * 1.7) ** 2
    rumble = r * roll * env(len(r), 0.06, length, 2.5)
    save("thunder", mix(0.35 * crack, rumble), 0.9)
    # Lluvia fuerte con ráfagas de viento (loop).
    length = 6.0
    hiss = bandpass(noise(length), 3200, q=0.7)
    patter = lowpass(noise(length), 900) * 0.5
    gust = 0.6 + 0.4 * np.sin(2 * np.pi * t(length) / (length / 2)) ** 2
    wind = bandpass(noise(length), 350 + 250 * gust, q=1.5) * gust
    save("rain_loop", seamless(hiss + patter + 0.8 * wind, 0.4), 0.6)
    crowd_sounds()
    trick_sounds()
    blizzard_sounds()
    voice_sounds()


def blizzard_sounds():
    """Nevada (la tormenta de los mapas de hielo): viento que aúlla y viene
    de a ráfagas, con el siseo de la nieve que vuela (loop). Tiene su propio
    azar: agregarlo no cambia los demás sonidos.
    Para hacer solo este (desde tools/):
    python3 -c "import make_sfx; make_sfx.blizzard_sounds()"
    """
    r = np.random.default_rng(23)
    length = 6.0
    n = int(SR * length)
    x = np.arange(n) / SR
    # Dos vaivenes que entran justo en el loop (1 y 2 vueltas): las ráfagas.
    gust = 0.5 + 0.5 * np.sin(2 * np.pi * x / length - 1.2)
    gust = 0.25 + 0.75 * gust * (0.7 + 0.3 * np.sin(2 * np.pi * 2 * x / length + 0.6))
    # El aullido: ruido por un filtro angosto que sube con la ráfaga.
    howl = bandpass(r.uniform(-1.0, 1.0, n), 380 + 420 * gust, q=3.2) * (0.35 + gust)
    # Un silbido fino arriba, solo con las ráfagas fuertes.
    whistle = bandpass(r.uniform(-1.0, 1.0, n), 1150 + 500 * gust, q=9.0) * 0.16 * gust ** 2
    # El fondo grave del viento y la nieve que vuela (siseo parejo).
    low = lowpass(r.uniform(-1.0, 1.0, n), 190) * 1.6
    hiss = fft_band(r.standard_normal(n), 3800, 7500) * 0.05 * (0.6 + 0.4 * gust)
    save("blizzard_loop", seamless(howl + whistle + low + hiss, 0.4), 0.6)


def fft_band(x, lo, hi):
    """Pasa-banda rápido (por FFT) entre lo y hi Hz, con bordes suaves."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    gain = np.clip((f - lo * 0.7) / (lo * 0.3), 0, 1) * np.clip((hi * 1.3 - f) / (hi * 0.3), 0, 1)
    return np.fft.irfft(spec * gain, len(x))


def babble(seconds, voices, r):
    """Mucha gente hablando y gritando a la vez: cada voz es ruido con
    formantes que suben y bajan a ritmo de sílabas."""
    n = int(SR * seconds)
    out = np.zeros(n)
    x = np.arange(n) / SR
    for _ in range(voices):
        center = r.uniform(500, 1600)
        v = fft_band(r.standard_normal(n), center * 0.6, center * 1.6)
        rate = r.uniform(2.5, 5.5)
        syll = np.clip(np.sin(2 * np.pi * rate * x + r.uniform(0, 6.3)), 0, 1) ** 1.5
        swell = 0.5 + 0.5 * np.sin(2 * np.pi * r.uniform(0.15, 0.5) * x + r.uniform(0, 6.3))
        out += v * (0.3 + 0.7 * syll) * swell
    return out


def crowd_sounds():
    """Público: murmullo en loop (de fondo, cerca de la gente) y festejo
    (cuando alguien pasa cerca o hace un truco frente a ellos)."""
    r = np.random.default_rng(42)
    length = 6.0
    murmur = babble(length, 36, r) + 0.6 * fft_band(r.standard_normal(int(SR * length)), 200, 1200)
    save("crowd_loop", seamless(murmur, 0.6), 0.55)
    # Festejo: el griterío sube rápido, silbidos que suben y aplausos.
    length = 2.6
    n = int(SR * length)
    x = np.arange(n) / SR
    shape = np.clip(x / 0.25, 0, 1) * np.exp(-1.1 * np.clip(x - 0.6, 0, None))
    roar = (babble(length, 40, r) * 1.4 + fft_band(r.standard_normal(n), 400, 3000)) * shape
    whistles = np.zeros(n)
    for _ in range(5):
        start = r.uniform(0.05, 0.8)
        dur = r.uniform(0.35, 0.7)
        f0 = r.uniform(1300, 2000)
        k = (x >= start) & (x < start + dur)
        tt = x[k] - start
        freq = f0 * (1 + 0.35 * tt / dur) + 25 * np.sin(2 * np.pi * 6 * tt)
        phase = 2 * np.pi * np.cumsum(freq) / SR
        whistles[k] += np.sin(phase) * np.sin(np.pi * tt / dur) * 0.35
    claps = np.zeros(n)
    for _ in range(90):
        at = int(r.uniform(0.1, 2.2) * SR)
        m = int(0.025 * SR)
        if at + m < n:
            claps[at:at + m] += fft_band(r.standard_normal(m), 900, 4000)[:m] * np.exp(-np.arange(m) / (0.006 * SR)) * 0.5
    save("cheer", roar + whistles * shape.max() + claps * shape, 0.9)


def trick_sounds():
    """Modo trucos: la bocina del crucero, el canto de la ballena y el clic de
    las cámaras de fotos (cuando el combo es muy grande)."""
    r = np.random.default_rng(77)
    # Bocina de barco: dos notas graves juntas, con cuerpo, que entran y se van despacio.
    length = 1.9
    x = np.arange(int(SR * length)) / SR
    horn = np.zeros(len(x))
    for f, a in ((146.8, 1.0), (185.0, 0.8)):
        for h, ha in enumerate((1.0, 0.55, 0.4, 0.22, 0.12, 0.06)):
            horn += a * ha * np.sin(2 * np.pi * f * (h + 1) * x + 0.3 * np.sin(2 * np.pi * 4.5 * x))
    shape = np.clip(x / 0.12, 0, 1) * np.clip((length - x) / 0.5, 0, 1)
    save("horn", horn * shape, 0.85)
    # Canto de ballena: un lamento que sube y baja, con eco.
    length = 2.6
    x = np.arange(int(SR * length)) / SR
    freq = 170 + 230 * np.sin(np.pi * np.clip(x / 1.5, 0, 1)) ** 2 - 60 * np.clip((x - 1.5) / 1.1, 0, 1)
    freq = freq * (1 + 0.025 * np.sin(2 * np.pi * 5.0 * x))
    phase = 2 * np.pi * np.cumsum(freq) / SR
    song = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase)
    song *= np.clip(x / 0.25, 0, 1) * np.clip((length - x) / 0.9, 0, 1)
    echo = np.zeros(len(song))
    d = int(SR * 0.28)
    echo[d:] = song[:-d] * 0.4
    save("whale", song + echo, 0.8)
    # Cámara de fotos: clic - clac.
    n = int(SR * 0.12)
    click = np.zeros(n)
    for at, amp in ((0.0, 1.0), (0.055, 0.7)):
        i = int(at * SR)
        m = int(0.03 * SR)
        click[i:i + m] += fft_band(r.standard_normal(m), 1800, 7000)[:m] * np.exp(-np.arange(m) / (0.004 * SR)) * amp
    save("shutter", click, 0.7)


VOWELS = {
    # Formantes (Hz) de cada vocal: las voces de los diálogos dicen "la vocal"
    # de lo que va apareciendo en el texto.
    "a": (780, 1250),
    "e": (500, 1850),
    "i": (330, 2250),
    "o": (520, 900),
    "u": (360, 760),
}


def voice_sounds():
    """Voces de los diálogos (ver DialogueBox): un pitito corto por vocal, una
    voz "de dibujito" con un tono que cae un poco y dos formantes. Cada
    personaje las toca más agudo o más grave (pitch_scale)."""
    r = np.random.default_rng(91)
    length = 0.085
    n = int(SR * length)
    x = np.arange(n) / SR
    for name, (f1, f2) in VOWELS.items():
        f0 = 210 * (1.0 - 0.1 * x / length)
        phase = 2 * np.pi * np.cumsum(f0) / SR
        # Tren de pulsos (diente de sierra suave) con un poco de aire.
        src = sum(np.sin(k * phase) / k for k in range(1, 14)) + 0.08 * r.standard_normal(n)
        v = bandpass(src, f1, q=5.0) + 0.6 * bandpass(src, f2, q=7.0) + 0.15 * src
        shape = np.clip(x / 0.008, 0, 1) * np.clip((length - x) / 0.03, 0, 1) ** 1.5
        save("voice_" + name, v * shape, 0.55)


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["voz"]:
        voice_sounds()
    else:
        main()
