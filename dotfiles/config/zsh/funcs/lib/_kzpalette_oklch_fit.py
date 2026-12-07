"""Ajuste de croma OkLCh al gamut sRGB, compartido por las rampas.

Modulo de `config/zsh/funcs/lib/`, subdirectorio de `fpath` que zsh no
recursa: no se autoloada. Las rampas lo cargan directo con `importlib` (una
sola vez por rampa, en proceso). No hay envoltorio zsh.

La conversion y la cuantizacion las hace `pastel`: no falla, recorta. El
ajuste reduce la croma probada hasta que el ida y vuelta conserva L, C y H
dentro de las tolerancias. Los parametros son L y H explicitos porque una
rampa puede mover L entre pasos manteniendo H.

`fit_chroma` reduce C en pasos multiplicativos y devuelve el primer intento
aceptado. Es determinista para la misma entrada y las mismas conversiones, pero
no calcula un maximo exacto: la aproximacion depende de C inicial y del numero
de pasos. `gamut_ceiling` estima un techo practico para las rampas mediante una
busqueda gruesa y biseccion. No recorre desde C=0: reduce desde `start` y puede
devolver 0 si ningun intento configurado pasa. Ambos resultados dependen de la
cuantizacion de `pastel` y de las tolerancias; no describen una frontera exacta.
"""

import re
import subprocess
import sys

FIT_MAX_TRIES = 24
FIT_CHROMA_FACTOR = 0.9
# Techo del gamut: arranque, paso de la busqueda gruesa, intentos y biseccion.
GAMUT_SEARCH_START = 0.4
GAMUT_SEARCH_FACTOR = 0.8
GAMUT_SEARCH_MAX_TRIES = 40
GAMUT_REFINE_STEPS = 8
FIT_LIGHTNESS_TOL = 0.004
FIT_CHROMA_TOL = 0.004
FIT_HUE_TOL = 2.0
OKLCH_HUE_PERIOD = 360.0

OKLCH_RE = re.compile(
    r"oklch\(\s*([-\d.]+)\s*,?\s+([-\d.]+)\s*,?\s+([-\d.]+)\s*\)",
    re.IGNORECASE,
)

class FitError(Exception):
    """pastel fallo o color no parseable."""

def run_pastel(*args):
    proc = subprocess.run(
        ["pastel", *args],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise FitError(f"pastel fallo: {proc.stderr.strip()}")
    return proc.stdout.strip()

def read_oklch(color):
    output = run_pastel("format", "oklch", color)
    match = OKLCH_RE.search(output)
    if not match:
        raise FitError(f"no se pudo leer OkLCh de {color}: {output}")
    return tuple(float(value) for value in match.groups())

def hue_distance(first_hue, second_hue):
    # 540 = OKLCH_HUE_PERIOD + 180: desplaza para medir la distancia circular.
    return abs(
        ((first_hue - second_hue) % OKLCH_HUE_PERIOD + 540.0) % OKLCH_HUE_PERIOD - 180.0
    )

def to_hex(lightness, chroma, hue):
    lightness = min(1.0, max(0.0, lightness))
    chroma = max(0.0, chroma)
    hue = hue % OKLCH_HUE_PERIOD
    return run_pastel("format", "hex", f"oklch({lightness:.6f} {chroma:.6f} {hue:.4f})")

def _fits(l, h, chroma):
    """(hex, entrada) con `chroma` representable a L/H tras ida y vuelta."""
    rounded_hex = to_hex(l, chroma, h)
    measured_l, measured_c, measured_h = read_oklch(rounded_hex)
    lightness_gap = abs(measured_l - l)
    chroma_gap = abs(measured_c - chroma)
    hue_gap = hue_distance(measured_h, h)
    hue_ok = hue_gap <= FIT_HUE_TOL or chroma < 0.01 or measured_c < 0.005
    return (
        lightness_gap <= FIT_LIGHTNESS_TOL and chroma_gap <= FIT_CHROMA_TOL and hue_ok
    ), rounded_hex

def fit_chroma(l, h, chroma):
    """Devuelve (hex, C) del primer intento aceptado al bajar C un 10%.

    El numero fijo de intentos limita cuanto se acerca al maximo; es una
    aproximacion determinista condicionada por la C inicial, no el maximo
    matematico exacto.
    """
    l = min(1.0, max(0.0, l))
    h = h % OKLCH_HUE_PERIOD
    trial_chroma = max(0.0, chroma)
    for _ in range(FIT_MAX_TRIES):
        fits, rounded_hex = _fits(l, h, trial_chroma)
        if fits:
            return rounded_hex, trial_chroma
        trial_chroma *= FIT_CHROMA_FACTOR
    return to_hex(l, 0.0, h), 0.0

def gamut_ceiling(l, h, start=GAMUT_SEARCH_START):
    """Estimacion del techo de C representable a L/H; 0.0 si no se encuentra.

    Dos fases: una busqueda geometrica gruesa que acota el techo entre un
    croma que entra y otro que no, y una biseccion que afina ese margen. Hace
    falta porque cerca de blanco y de negro el techo es tan bajo (C < 0.03)
    que FIT_MAX_TRIES no llega desde `start`; el resultado estima el techo, no es
    un maximo exacto. La busqueda no recorre desde cero: reduce desde `start`
    y devuelve 0 si no encuentra ningun intento aceptado.
    """
    l = min(1.0, max(0.0, l))
    h = h % OKLCH_HUE_PERIOD
    high = max(0.0, start)
    if _fits(l, h, high)[0]:
        return high
    # Baja en pasos gruesos hasta el primero que entra: ese es `low`.
    low = high
    for _ in range(GAMUT_SEARCH_MAX_TRIES):
        low *= GAMUT_SEARCH_FACTOR
        if _fits(l, h, low)[0]:
            break
    else:
        return 0.0
    for _ in range(GAMUT_REFINE_STEPS):
        middle = (low + high) / 2.0
        if _fits(l, h, middle)[0]:
            low = middle
        else:
            high = middle
    return low

def main(argv):
    if len(argv) < 3 or len(argv) % 3:
        print(">>FAIL uso: _kzpalette_oklch_fit.py <L> <H> <croma>...", file=sys.stderr)
        return 2
    try:
        values = [float(value) for value in argv]
    except ValueError:
        print(">>FAIL L, H y croma deben ser numeros", file=sys.stderr)
        return 2
    try:
        for offset in range(0, len(values), 3):
            l, h, chroma = values[offset : offset + 3]
            rounded_hex, fitted = fit_chroma(l, h, chroma)
            print(f"{rounded_hex} {fitted:.6f}")
    except FitError as error:
        print(f">>FAIL {error}", file=sys.stderr)
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
