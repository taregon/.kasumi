"""Ajuste de croma OkLCh al gamut sRGB, compartido por las rampas.

Modulo de `config/zsh/funcs/lib/`, subdirectorio de `fpath` que zsh no
recursa: no se autoloada. Las rampas lo cargan directo con `importlib` (una
sola vez por rampa, en proceso). No hay envoltorio zsh.

La conversion y la cuantizacion las hace `pastel`: no falla, recorta. El
ajuste reduce la croma probada hasta que el ida y vuelta conserva L, C y H
dentro de las tolerancias. Los parametros son L y H explicitos porque una
rampa puede mover L entre pasos manteniendo H.
"""

import re
import subprocess
import sys

FIT_TRIES = 24
FIT_FACTOR = 0.9
TOL_L = 0.004
TOL_C = 0.004
TOL_H = 2.0
HUE_MAX = 360.0

OKLCH_RE = re.compile(
    r"oklch\(\s*([-\d.]+)\s*,?\s+([-\d.]+)\s*,?\s+([-\d.]+)\s*\)",
    re.IGNORECASE,
)


class FitError(Exception):
    """pastel fallo o color no parseable."""


def run_pastel(*args):
    proc = subprocess.run(
        ["pastel", *args], stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, text=True,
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


def hue_distance(first, second):
    # 540 = HUE_MAX + 180: desplaza para medir la distancia circular.
    return abs(((first - second) % HUE_MAX + 540.0) % HUE_MAX - 180.0)


def to_hex(l, c, h):
    l = min(1.0, max(0.0, l))
    c = max(0.0, c)
    h = h % HUE_MAX
    return run_pastel("format", "hex", f"oklch({l:.6f} {c:.6f} {h:.4f})")


def fit_chroma(l, h, chroma):
    """Devuelve (hex, croma) con el mayor croma que entra en gamut."""
    l = min(1.0, max(0.0, l))
    h = h % HUE_MAX
    trial_chroma = max(0.0, chroma)
    for _ in range(FIT_TRIES):
        rounded_hex = to_hex(l, trial_chroma, h)
        measured_l, measured_c, measured_h = read_oklch(rounded_hex)
        lightness_gap = abs(measured_l - l)
        chroma_gap = abs(measured_c - trial_chroma)
        hue_gap = hue_distance(measured_h, h)
        hue_ok = hue_gap <= TOL_H or trial_chroma < 0.01 or measured_c < 0.005
        if lightness_gap <= TOL_L and chroma_gap <= TOL_C and hue_ok:
            return rounded_hex, trial_chroma
        trial_chroma *= FIT_FACTOR
    return to_hex(l, 0.0, h), 0.0


def main(argv):
    if len(argv) < 3 or len(argv) % 3:
        print(">>FAIL uso: _kzpalette_oklch_fit.py <L> <H> <croma>...",
              file=sys.stderr)
        return 2
    try:
        values = [float(value) for value in argv]
    except ValueError:
        print(">>FAIL L, H y croma deben ser numeros", file=sys.stderr)
        return 2
    try:
        for offset in range(0, len(values), 3):
            l, h, chroma = values[offset:offset + 3]
            rounded_hex, fitted = fit_chroma(l, h, chroma)
            print(f"{rounded_hex} {fitted:.6f}")
    except FitError as error:
        print(f">>FAIL {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
