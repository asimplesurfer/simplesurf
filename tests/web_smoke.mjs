// Prueba de humo en navegador: abre el build web en Chromium (sin pantalla),
// spamea Espacio, gira, y saca capturas. Falla si el navegador muestra errores
// (por ejemplo, un shader que no compila en WebGL).
//
// Uso: node tests/web_smoke.mjs <url> <carpeta_capturas>
import { chromium } from 'playwright';
import fs from 'node:fs';

const url = process.argv[2] ?? 'http://localhost:8000/index.html';
const outDir = process.argv[3] ?? 'screens';
const printBase64 = process.env.PRINT_SCREENSHOTS === '1';
fs.mkdirSync(outDir, { recursive: true });

const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
});
// Pantalla chica: el CI dibuja por software y tarda según los píxeles.
const page = await browser.newPage({ viewport: { width: 640, height: 360 } });

const problems = [];
page.on('console', (msg) => {
  const text = msg.text();
  console.log(`[navegador:${msg.type()}] ${text}`);
  if (msg.type() === 'error' || /SHADER ERROR|SCRIPT ERROR|ERROR:/.test(text)) {
    problems.push(text);
  }
});
page.on('pageerror', (err) => {
  console.log(`[navegador:excepción] ${err.message}`);
  problems.push(err.message);
});

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// En CI el navegador dibuja por software: un cuadro puede tardar mucho (sobre
// todo al empezar la carrera, mientras se compilan los materiales). Esta
// prueba busca errores, no mide la velocidad (eso es web_perf.mjs): la
// captura tiene más margen que los 30 s de Playwright.
const SHOT_TIMEOUT_MS = 90000;

async function shot(name) {
  const file = `${outDir}/${name}.jpg`;
  await page.screenshot({ path: file, type: 'jpeg', quality: 60, timeout: SHOT_TIMEOUT_MS });
  console.log(`captura: ${file}`);
  if (printBase64) {
    console.log(`BEGIN_SCREENSHOT ${name}`);
    console.log(fs.readFileSync(file).toString('base64'));
    console.log(`END_SCREENSHOT ${name}`);
  }
}

// Cada captura en carrera tarda unos 35 s en el CI: se saca una por momento
// (menú, creador, largada, parado, andando, golpe de ola, pausa y demo). En
// los demás momentos (caída, turbo, derrape, truco, gotas) alcanza con
// esperar a que el juego dibuje un par de cuadros: así sus shaders se
// compilan igual y un error se ve en la consola.
async function frames(name, count = 2) {
  const t0 = Date.now();
  await page.evaluate(
    (count) =>
      new Promise((resolve) => {
        let left = count;
        const tick = () => (--left <= 0 ? resolve() : requestAnimationFrame(tick));
        requestAnimationFrame(tick);
        setTimeout(resolve, 60000);
      }),
    count
  );
  console.log(`dibujado: ${name} (${count} cuadros en ${Date.now() - t0} ms)`);
}

async function mash(times, intervalMs) {
  for (let i = 0; i < times; i++) {
    await page.keyboard.down('Space');
    await sleep(30);
    await page.keyboard.up('Space');
    await sleep(intervalMs - 30);
  }
}

async function tap(key, times = 1) {
  for (let i = 0; i < times; i++) {
    await page.keyboard.down(key);
    await sleep(60);
    await page.keyboard.up(key);
    await sleep(120);
  }
}

await page.goto(url);
await page.waitForSelector('canvas');
// Esperar a que cargue el motor y arranque el menú. Si ya arrancó la demo
// (10 s sin tocar nada), el clic vuelve al menú. (Arriba al medio: ahí el
// menú principal no tiene nada para elegir.)
await sleep(12000);
await page.mouse.click(320, 6);
// La primera vez (navegador nuevo) arranca solo el tutorial: el Viejo Lobo
// saluda (subtítulos con su cara). Manteniendo ESPACIO se saltea: vuelve al
// menú y no se abre más.
await sleep(5000);
await shot('00_tutorial');
await page.keyboard.down('Space');
await sleep(1600);
await page.keyboard.up('Space');
await sleep(5000);
// Menú principal (el clic cae en el mar, no elige nada; ESC por las dudas).
await tap('Escape');
await sleep(500);
await shot('0_menu');
// El surfista del fondo anda solo y cada tanto dobla fuerte, derrapa o salta:
// unos segundos para que haga algo (y se dibujen su estela y sus
// salpicaduras: si un shader no compila, se ve en la consola).
await sleep(7000);
await frames('0_menu_surfista', 3);
// Se lo gira manteniendo E...
await page.keyboard.down('KeyE');
await sleep(900);
await page.keyboard.up('KeyE');
await frames('0_menu_girado', 2);
// ...y arrastrando sobre el mar.
await page.mouse.move(700, 300);
await page.mouse.down();
await page.mouse.move(820, 300, { steps: 6 });
await page.mouse.up();
await frames('0_menu_arrastrado', 2);
// ESPACIO: Un jugador -> Carrera -> cuántos juegan (1) -> tarjetas.
await tap('Space');
await sleep(500);
await shot('0a_modos');
await tap('Space');
await sleep(500);
await tap('Space');
await sleep(1500);
// Tarjeta de J1: ESPACIO une el teclado; ▶ x3 hasta Pelo; ESPACIO entra y ▶
// cambia el peinado.
await tap('Space');
await tap('ArrowRight', 3);
await sleep(2500);
await shot('0b_creador_pelo');
await tap('Space');
await tap('ArrowRight');
await sleep(800);
await frames('0c_creador_elegido');
// ENTER: listo -> la partida (armá la carrera); ENTER: ¡a surfear!
await tap('Escape');
await tap('Enter');
await sleep(800);
await frames('0d_partida');
await tap('Enter');
// Carga de la carrera y cuenta regresiva.
await sleep(6000);
await shot('1_largada');

// Caerse a propósito (F) para ver el agua y la barra de levantarse.
await tap('KeyF');
await sleep(1200);
await frames('1b_caido');

await mash(5, 100);
await sleep(300);
await frames('2_acostado');

await mash(12, 100);
await sleep(600);
await shot('3_parado');

// Avanza solo (ya no hace falta W).
await sleep(3000);
await shot('4_andando');
await page.keyboard.down('KeyE');
await sleep(800);
await frames('4b_turbo');
await page.keyboard.up('KeyE');

await page.keyboard.down('KeyD');
await sleep(500);
await frames('5_estela');
await page.keyboard.down('ShiftLeft');
await sleep(450);
await frames('6_derrape');
await page.keyboard.up('ShiftLeft');
await page.keyboard.up('KeyD');
await sleep(1500);

await page.keyboard.down('Space');
await sleep(350);
await frames('7_truco');
await page.keyboard.up('Space');
await sleep(2000);

await sleep(3000);
await frames('8_olas');

// Efecto de atravesar una ola (F8 lo dispara), en cámara lenta (F7) para verlo.
await tap('F7');
await sleep(1500);
await tap('F8');
await shot('8d_golpe_ola');
await sleep(2500);
await frames('8e_golpe_ola_2');
await sleep(4000);
await frames('8f_gotas');
await sleep(5000);
await frames('8g_gotas_tarde');
await tap('F7');


// Pausa: el juego queda atrás desenfocado y con luces (y el menú encima).
await tap('Escape');
await sleep(1500);
await shot('8h_pausa');

// Volver al menú y no tocar nada: arranca la demo de bots con pantalla dividida.
await sleep(24500);
await shot('9_demo');
await sleep(8000);
await frames('9b_demo');

// El editor de mapas dentro del juego (ver core/editor/map_editor.gd): con
// "?editor" abre solo; "Probar solo" arranca una carrera en el mapa del
// editor, y ESC vuelve al editor.
const editorOpen = () => page.evaluate(() => !!(window.simpleSurf && window.simpleSurf.visible));
async function waitEditor(open, what) {
  try {
    await page.waitForFunction((open) => !!(window.simpleSurf && window.simpleSurf.visible) === open, open, { timeout: 120000 });
  } catch {
    problems.push(`editor de mapas: ${what}`);
  }
}
await page.goto(url + '?editor');
await page.waitForSelector('canvas');
await waitEditor(true, 'no abrió con ?editor');
const editor = page.frameLocator('#map-editor');
try {
  await editor.locator('#testSoloBtn').click({ timeout: 60000 });
} catch {
  problems.push('editor de mapas: no está el botón Probar solo');
}
await waitEditor(false, 'Probar no arrancó la carrera');
// La carga de la carrera y la cuenta regresiva.
await sleep(6000);
await shot('10_prueba_de_mapa');
await page.keyboard.press('Escape');
await waitEditor(true, 'ESC en la prueba no volvió al editor');
await sleep(1000);
await shot('11_editor_de_mapas');
try {
  await editor.locator('#backBtn').click({ timeout: 60000 });
} catch {
  problems.push('editor de mapas: no está el botón Volver al juego');
}
await waitEditor(false, 'Volver al juego no cerró el editor');
await frames('12_menu_tras_editor', 2);
console.log(`editor de mapas: ${(await editorOpen()) ? 'quedó abierto' : 'cerrado, de vuelta en el menú'}`);

await browser.close();

if (problems.length > 0) {
  console.log(`\n${problems.length} error(es) en el navegador:`);
  for (const p of problems) console.log(` - ${p}`);
  process.exit(1);
}
console.log('\nNAVEGADOR OK');
