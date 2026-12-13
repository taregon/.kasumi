"""Ajuste de croma OkLCh al gamut sRGB, compartido por rampas y helpers de tono.

Modulo de `config/zsh/funcs/lib/`, subdirectorio de `fpath` que zsh no
recursa: no se autoloada. Las rampas lo cargan directo con `importlib` (una
sola vez por rampa, en proceso). No hay envoltorio zsh.

La conversion y la cuantizacion las hace `pastel`: no falla, recorta. El
ajuste reduce la croma probada hasta que el ida y vuelta conserva L, C y H
dentro de las tolerancias. Los parametros son lightness y hue explicitos porque
una rampa puede mover L entre pasos manteniendo H.

`fit_chroma` reduce la croma en pasos multiplicativos y devuelve el primer
intento aceptado. Es determinista para la misma entrada y las mismas
conversiones, pero no calcula un maximo exacto: la aproximacion depende de la
croma inicial y del numero de intentos. `gamut_ceiling` estima un techo practico
para las rampas mediante una busqueda gruesa y biseccion. No recorre desde
croma cero: reduce desde `initial_chroma` y puede devolver 0 si ningun intento
configurado pasa. Ambos resultados dependen de la cuantizacion de `pastel` y de
las tolerancias; no describen una frontera exacta.
"""

import re
import subprocess
import sys

CHROMA_FIT_MAX_ATTEMPTS = 24
CHROMA_FIT_STEP_FACTOR = 0.9
# Techo del gamut: croma de arranque, factor de la busqueda gruesa, pasos
# maximos de esa busqueda e iteraciones de la biseccion.
GAMUT_SEARCH_INITIAL_CHROMA = 0.4
GAMUT_SEARCH_COARSE_FACTOR = 0.8
GAMUT_SEARCH_MAX_STEPS = 40
GAMUT_BISECTION_ITERATIONS = 8
LIGHTNESS_TOLERANCE = 0.004
CHROMA_TOLERANCE = 0.004
HUE_TOLERANCE_DEGREES = 2.0
HUE_PERIOD_DEGREES = 360.0
# Rotacion de tonos: extremos de L al girar y umbral de croma neutra. Acotar
# L evita la variante casi blanca (a L muy alta el gamut apenas admite croma
# y las filas rotadas se vuelven indistinguibles); sin croma no hay tono que
# girar y las filas repiten el color pedido.
ROTATION_L_MIN = 0.35
ROTATION_L_MAX = 0.80
NEUTRAL_CHROMA = 0.005

OKLCH_PATTERN = re.compile(
    r"oklch\(\s*([-\d.]+)\s*,?\s+([-\d.]+)\s*,?\s+([-\d.]+)\s*\)",
    re.IGNORECASE,
)

class FitError(Exception):
    """pastel fallo o color no parseable."""

def run_pastel_many(prefix, values):
    """Una llamada `pastel <prefix> <valores...>`: una linea por valor.

    `pastel format` acepta varios colores en una invocacion, asi que el lote
    cuesta un proceso sin importar cuantos valores lleve. Devuelve las lineas
    de salida; quien llama valida el conteo contra lo pedido.
    """
    if not values:
        return []
    completed_process = subprocess.run(
        ["pastel", *prefix, *values],
        capture_output=True,
        text=True,
    )
    if completed_process.returncode != 0:
        raise FitError(f"pastel fallo: {completed_process.stderr.strip()}")
    return completed_process.stdout.strip().splitlines()

def run_pastel(*arguments):
    # Un solo valor: el lote de uno, con sus lineas reunidas sin el recorte
    # final que la salida de un color no lleva.
    return "\n".join(run_pastel_many(arguments[:-1], arguments[-1:]))

def read_oklch(color):
    pastel_output = run_pastel("format", "oklch", color)
    oklch_match = OKLCH_PATTERN.search(pastel_output)
    if not oklch_match:
        raise FitError(f"no se pudo leer OkLCh de {color}: {pastel_output}")
    return tuple(float(component) for component in oklch_match.groups())

def hue_distance(reference_hue, measured_hue):
    # 540 = HUE_PERIOD_DEGREES + 180: desplaza para medir la distancia circular.
    half_period_offset = HUE_PERIOD_DEGREES / 2.0
    shifted_hue = (reference_hue - measured_hue) % HUE_PERIOD_DEGREES
    return abs(
        (shifted_hue + half_period_offset + HUE_PERIOD_DEGREES) % HUE_PERIOD_DEGREES
        - half_period_offset
    )

def read_oklch_many(colors):
    lines = run_pastel_many(("format", "oklch"), colors)
    if len(lines) != len(colors):
        raise FitError(f"pastel no devolvio un OkLCh por color: {lines}")
    measured = []
    for line in lines:
        oklch_match = OKLCH_PATTERN.search(line)
        if not oklch_match:
            raise FitError(f"no se pudo leer OkLCh: {line}")
        measured.append(tuple(float(component) for component in oklch_match.groups()))
    return measured

def _oklch_text(lightness, chroma, hue):
    lightness = min(1.0, max(0.0, lightness))
    chroma = max(0.0, chroma)
    hue = hue % HUE_PERIOD_DEGREES
    return f"oklch({lightness:.6f} {chroma:.6f} {hue:.4f})"

def to_hex(lightness, chroma, hue):
    return run_pastel("format", "hex", _oklch_text(lightness, chroma, hue))

def to_hex_many(triples):
    lines = run_pastel_many(
        ("format", "hex"), [_oklch_text(*triple) for triple in triples]
    )
    if len(lines) != len(triples):
        raise FitError(f"pastel no devolvio un hex por color: {lines}")
    return lines

def _within_tolerance(lightness, hue, chroma, measured):
    """Si el ida y vuelta conserva L, C y H dentro de las tolerancias."""
    measured_lightness, measured_chroma, measured_hue = measured
    lightness_gap = abs(measured_lightness - lightness)
    chroma_gap = abs(measured_chroma - chroma)
    hue_gap = hue_distance(measured_hue, hue)
    hue_within_tolerance = (
        hue_gap <= HUE_TOLERANCE_DEGREES or chroma < 0.01 or measured_chroma < 0.005
    )
    return (
        lightness_gap <= LIGHTNESS_TOLERANCE
        and chroma_gap <= CHROMA_TOLERANCE
        and hue_within_tolerance
    )

def _fits(lightness, hue, chroma):
    """(representable, hex) de `chroma` a ese lightness/hue tras ida y vuelta."""
    rounded_hex = to_hex(lightness, chroma, hue)
    within_tolerance = _within_tolerance(
        lightness, hue, chroma, read_oklch(rounded_hex)
    )
    return within_tolerance, rounded_hex

def fit_chroma(lightness, hue, chroma):
    """Devuelve (hex, croma) del primer intento aceptado al bajar la croma 10%.

    El numero fijo de intentos limita cuanto se acerca al maximo; es una
    aproximacion determinista condicionada por la croma inicial, no el maximo
    matematico exacto.
    """
    lightness = min(1.0, max(0.0, lightness))
    hue = hue % HUE_PERIOD_DEGREES
    trial_chroma = max(0.0, chroma)
    for _attempt in range(CHROMA_FIT_MAX_ATTEMPTS):
        representable, rounded_hex = _fits(lightness, hue, trial_chroma)
        if representable:
            return rounded_hex, trial_chroma
        trial_chroma *= CHROMA_FIT_STEP_FACTOR
    return to_hex(lightness, 0.0, hue), 0.0

def rotate_hues(color, rotations):
    """Devuelve [(hex, rotacion)] rotando el tono de `color` en OkLCh.

    La L objetivo sale de acotar la del pedido, salvo croma despreciable, que
    se conserva tal cual; la croma objetivo es siempre la del pedido y
    `fit_chroma` la baja lo justo para que el ida y vuelta conserve L, C y H.
    `FitError` de pastel se propaga sin envolver.

    Las rotaciones avanzan en lockstep: en cada ronda se convierte el lote
    pendiente con una sola llamada a pastel por paso (hex y lectura OkLCh),
    en vez de dos procesos por intento y rotacion como saldria de encadenar
    `fit_chroma`. Cada rotacion sigue la misma secuencia de cromas de prueba
    y se detiene en el mismo intento aceptado; solo cambia donde se paga el
    proceso.
    """
    lightness, chroma, hue = read_oklch(color)
    target_lightness = lightness
    if chroma > NEUTRAL_CHROMA:
        target_lightness = min(ROTATION_L_MAX, max(ROTATION_L_MIN, lightness))
    rotations = list(rotations)
    hues = [(hue + rotation) % HUE_PERIOD_DEGREES for rotation in rotations]
    resolved = [None] * len(rotations)
    pending = list(range(len(rotations)))
    trial_chromas = [max(0.0, chroma)] * len(rotations)
    for _attempt in range(CHROMA_FIT_MAX_ATTEMPTS):
        if not pending:
            break
        hexes = to_hex_many(
            [(target_lightness, trial_chromas[i], hues[i]) for i in pending]
        )
        measured = read_oklch_many(hexes)
        still_pending = []
        for i, rounded_hex, measured_oklch in zip(pending, hexes, measured):
            if _within_tolerance(
                target_lightness, hues[i], trial_chromas[i], measured_oklch
            ):
                resolved[i] = rounded_hex
            else:
                trial_chromas[i] *= CHROMA_FIT_STEP_FACTOR
                still_pending.append(i)
        pending = still_pending
    if pending:
        fallback = to_hex_many([(target_lightness, 0.0, hues[i]) for i in pending])
        for i, rounded_hex in zip(pending, fallback):
            resolved[i] = rounded_hex
    return [(resolved[i], rotations[i]) for i in range(len(rotations))]

def gamut_ceiling(lightness, hue, initial_chroma=GAMUT_SEARCH_INITIAL_CHROMA):
    """Estimacion del techo de croma representable a ese lightness/hue; 0.0 si no hay.

    Dos fases: una busqueda geometrica gruesa que acota el techo entre un
    croma que entra y otro que no, y una biseccion que afina ese margen. Hace
    falta porque cerca de blanco y de negro el techo es tan bajo (C < 0.03)
    que CHROMA_FIT_MAX_ATTEMPTS no llega desde `initial_chroma`; el resultado
    estima el techo, no es un maximo exacto. La busqueda no recorre desde cero:
    reduce desde `initial_chroma` y devuelve 0 si no encuentra ningun intento
    aceptado.
    """
    lightness = min(1.0, max(0.0, lightness))
    hue = hue % HUE_PERIOD_DEGREES
    chroma_outside = max(0.0, initial_chroma)
    if _fits(lightness, hue, chroma_outside)[0]:
        return chroma_outside
    # Baja en pasos gruesos hasta el primero que entra: ese es `chroma_inside`.
    chroma_inside = chroma_outside
    for _step in range(GAMUT_SEARCH_MAX_STEPS):
        chroma_inside *= GAMUT_SEARCH_COARSE_FACTOR
        if _fits(lightness, hue, chroma_inside)[0]:
            break
    else:
        return 0.0
    for _iteration in range(GAMUT_BISECTION_ITERATIONS):
        chroma_midpoint = (chroma_inside + chroma_outside) / 2.0
        if _fits(lightness, hue, chroma_midpoint)[0]:
            chroma_inside = chroma_midpoint
        else:
            chroma_outside = chroma_midpoint
    return chroma_inside

def main(arguments):
    if len(arguments) < 3 or len(arguments) % 3:
        print(">>FAIL uso: _kzpalette_oklch_fit.py <L> <H> <croma>...", file=sys.stderr)
        return 2
    try:
        numbers = [float(argument) for argument in arguments]
    except ValueError:
        print(">>FAIL L, H y croma deben ser numeros", file=sys.stderr)
        return 2
    try:
        for offset in range(0, len(numbers), 3):
            lightness, hue, chroma = numbers[offset : offset + 3]
            rounded_hex, fitted_chroma = fit_chroma(lightness, hue, chroma)
            print(f"{rounded_hex} {fitted_chroma:.6f}")
    except FitError as error:
        print(f">>FAIL {error}", file=sys.stderr)
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
