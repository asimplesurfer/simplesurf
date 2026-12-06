# Simulaciones de carreras de bots

Registros de carreras sin pantalla (`tools/sim_batch.sh`), comprimidos, para
analizarlos con `tools/sim_report.py` (no van en el build web).

    python3 tools/sim_report.py tests/sims/run1
    python3 tools/sim_report.py tests/sims/run2 --tactica

Cada carpeta: `<mapa>_s<semilla>.json.gz` (el registro, igual al que se
descarga al terminar una carrera, con `slip`, `wake_of` y `route`), su `.log`. Con
`--json archivo` sim_report.py guarda lo que calcula, por carrera.

## run1 (2026-11-30, build 511)

4 bots Imposible, 2 vueltas, 15 minutos: 28 en Tropical y 22 en Amazonas.

- Amazonas: el ganador hace 104,4 s de mediana (antes de la red de caminos,
  ~122 s). Tropical: 147,5 s.
- Final: el que va primero a 300 m de la meta gana el 38 %; a 200 m, el 54 %;
  a 100 m, el 82 %; a 50 m, el 94 %.
- Los que ganan de atrás pasan al primero sobre todo entre 100 y 300 m de la
  meta, casi siempre sin rebufo en ese momento (en saltos de ola).
- Pasar con rebufo: saliendo de la estela con 0,6-0,9 lo pasa en 5 s el 55 %;
  con menos de 0,3, el 12 %.
- Salir de la estela a menos de 8 m del dueño: 45 % de las veces lo tira con
  un derrape (a 12-20 m, 3 %).

## run2 (mismo código + pull_out_time 1 s; un bot por carrera con final_wake_hold 150)

- Quedarse en la estela en la última vuelta hasta 150 m de la meta y recién
  ahí atacar **empeora**: ese bot ganó 7 de 50 (14 %, sin ventaja sería 25 %).
- Abrirse antes según lo rápido que se acerca (pull_out_time) no cambió los
  derrapes recibidos (3,8 por corredor por carrera, contra 3,5).
