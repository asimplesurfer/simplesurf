#!/usr/bin/env bash
# Muchas carreras de bots sin pantalla (tools/bot_race.gd), en paralelo, hasta
# que se acaba el tiempo. Alterna los mapas. Guarda el registro de cada una
# (comprimido) en la carpeta de salida, para analizarlas después
# (tools/sim_report.py).
#
#   tools/sim_batch.sh <carpeta> <minutos> <procesos> <nivel> <mapa1> [mapa2 ...]
#   tools/sim_batch.sh tests/sims/run1 15 4 4 tropical amazonas
#
# Con AJUSTES="final_wake_hold:150" (variable de entorno), en cada carrera un
# bot distinto ((semilla / 2) % 4) usa esos ajustes: así se compara contra los demás.
set -u
out=${1:?carpeta}
minutes=${2:-15}
jobs=${3:-4}
level=${4:-4}
shift 4
maps=("$@")
[ ${#maps[@]} -eq 0 ] && maps=(tropical amazonas)
mkdir -p "$out"
deadline=$(( $(date +%s) + minutes * 60 ))

worker() {
	local w=$1
	local i=0
	while [ "$(date +%s)" -lt "$deadline" ]; do
		local n=$(( i * jobs + w ))
		local map=${maps[$(( n % ${#maps[@]} ))]}
		local seed=$(( 1000 + n ))
		local file="$out/${map}_s${seed}.json"
		godot --headless --path . --fixed-fps 60 --script res://tools/bot_race.gd -- \
			mapa="$map" vueltas=2 bots=4 nivel="$level" semilla="$seed" salida="$file" \
			${AJUSTES:+tactica=$(( (seed / 2) % 4 )) ajustes=$AJUSTES} \
			> "$out/${map}_s${seed}.log" 2>&1
		# Si se cortó por el tiempo a mitad de carrera, igual queda (se descarta al analizar).
		[ -f "$file" ] && gzip -f "$file"
		i=$(( i + 1 ))
	done
}

for w in $(seq 0 $(( jobs - 1 ))); do
	worker "$w" &
done
wait
echo "listo: $(ls "$out"/*.json.gz 2>/dev/null | wc -l) carreras en $out"
