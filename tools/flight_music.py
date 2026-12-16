"""Render the flight miniatures. Requires numpy, scipy, soundfile and curl.
python3 tools/flight_music.py --fetch   # cache CC0 samples, then render
python3 tools/flight_music.py           # offline from scratch/music

VSCO 2 Community Edition, Versilian Studios. Upright by Simon Dalzell
(Ivy Audio), solo violin from Strings/Solo Violin. Source and CC0 license:
https://github.com/sgossner/VSCO-2-CE/tree/440300901dfe9275fd84e0b7763af1f8443ae62e
"""
import subprocess
import sys
from functools import lru_cache
from pathlib import Path
from urllib.parse import quote

import numpy as np
import soundfile as sf
from scipy import signal
from scipy.interpolate import PchipInterpolator

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / 'scratch/music'
OUT = ROOT / 'assets/audio/music'
BASE = 'https://raw.githubusercontent.com/sgossner/VSCO-2-CE/440300901dfe9275fd84e0b7763af1f8443ae62e/'
RATE = 32000
PIANO = {21+2*i: f'p{i:03}' for i in range(12, 31, 2)}
VIOLIN = {69: 'vA4', 72: 'vC5', 76: 'vE5', 81: 'vA5', 84: 'vC6'}


def fetch():
    CACHE.mkdir(parents=True, exist_ok=True)
    paths = {s: f'Keys/Upright Piano/Player_dyn1_rr1_{s[1:]}.wav' for s in PIANO.values()}
    paths.update({s: f'Strings/Solo Violin/Arco Vib/LLVln_ArcoVib_{s[1:]}_p.wav'
                  for s in VIOLIN.values()})
    paths['pluck'] = 'Strings/Solo Violin/Pizz/LLVln_Pizz_E5_p_RR1.wav'
    for name, path in paths.items():
        dest = CACHE / (name+'.wav')
        if not dest.exists():
            subprocess.run(['curl', '-fsSL', '--retry', '2', BASE+quote(path), '-o', dest], check=True)


# Each bow line has note changes (seconds, MIDI) and a continuous pressure
# curve (seconds, fraction of peak). Let the crest fall between note changes.
LINES = {
    'paper': ([(0,76),(2.35,78),(3.7,81),(5.12,76)],
              [(0,0),(1.6,.39),(4.16,1),(5.25,.52),(6.3,.46),(8,0)]),
    'veil': ([(0,69),(3.23,71),(4.04,73),(6.38,71)],
             [(0,0),(2,.54),(3.12,.43),(4.95,1),(7,.37),(9,0)]),
    'lift': ([(0,76),(2.76,81),(4.9,83),(5.64,81),(7.1,78)],
             [(0,0),(1.92,.41),(3.6,.75),(5.17,1),(6.8,.44),(9,0)]),
    'answer': ([(0,76),(1.64,78),(2.3,73)],
               [(0,0),(1.33,.84),(1.91,1),(2.8,.61),(4.6,0)]),
    'halo': ([(0,83),(2.38,81),(3.58,78),(5.18,81)],
             [(0,0),(1.84,.68),(3.18,.44),(4.46,1),(6,.57),(8,0)]),
    'tide': ([(0,72),(2.07,71),(4.87,74),(6.04,71)],
             [(0,0),(1.52,.46),(3.14,1),(4.72,.38),(5.55,.63),(8,0)]),
    'hinge': ([(0,76),(1.72,77),(2.44,71)],
              [(0,0),(1.15,.55),(2.08,1),(2.7,.33),(5,0)]),
}

# Time in seconds, instrument, MIDI pitch or line, gain, sustain, stereo position.
# The opening ninth returns in fragments, sometimes with one note displaced.
PIECES = {
    'paper': [(0.4,'p',50,.62,8,-.24), (1.12,'p',64,.82,7,.1),
              (3.6,'p',69,.5,6,.21), (5.2,'v','paper',.36,8,.32), (8.58,'p',66,.41,6,-.1)],
    'drift': [(0,'air',57,.26,13,-.18), (2.2,'p',73,.75,7,.25),
              (3.04,'p',71,.52,6,.2), (7.7,'p',52,.51,7,-.25)],
    'lichen': [(.27,'p',55,.58,8,-.28), (.39,'p',62,.64,8,-.12),
               (2.8,'p',71,.74,7,.3), (6.7,'p',69,.35,6,.19)],
    'veil': [(0,'air',50,.29,14,.15), (2.4,'v','veil',.39,9,-.32),
             (6.6,'p',76,.46,6,.25), (7.7,'p',73,.38,6,.12)],
    'rain': [(.3,'p',76,.55,6,.3), (1.16,'p',69,.76,7,.2),
             (1.42,'p',62,.55,7,-.12), (6.22,'p',59,.4,7,-.25)],
    'lift': [(0,'v','lift',.36,9,.33), (2.15,'p',57,.58,8,-.24),
             (3.45,'p',64,.67,7,.08), (9.0,'v','answer',.21,4.6,.27)],
    'halo': [(0,'air',62,.24,13,-.26), (1.4,'v','halo',.30,8,.22),
             (5.9,'p',66,.66,7,.08), (6.15,'p',73,.42,6,.21)],
    'shoal': [(0,'air',45,.26,15,-.15), (2.1,'p',64,.69,8,.23),
              (4.4,'p',59,.62,7,.05), (9.7,'p',62,.48,6,-.2)],
    'tide': [(0,'v','tide',.35,8,.31), (1.75,'p',55,.58,8,-.2),
             (3.4,'p',69,.66,7,.18), (8.1,'p',67,.42,7,-.07)],
    'hinge': [(.2,'x',76,.52,1.3,-.32), (.93,'x',77,.36,1.3,.34),
              (2.55,'p',59,.58,7,-.12), (3.82,'v','hinge',.26,5,.24)],
    'hollow': [(.2,'p',49,.48,8,-.22), (1.8,'x',79,.55,1.3,.36),
               (2.15,'x',78,.41,1.3,-.33), (5.2,'p',68,.55,6,.05)],
}


@lru_cache(None)
def sample(name):
    x, rate = sf.read(CACHE / (name+'.wav'), always_2d=True)
    return x.mean(axis=1), rate


def violin(line, t):
    changes, pressure = LINES[line]
    swell = PchipInterpolator(*zip(*pressure))(t)
    x = np.zeros_like(t)
    # Crossfade inside sustained bows, keeping the recorded vibrato. The
    # overlap is short enough that the adjacent pitches don't form chords.
    overlap = .12
    for i, (at, note) in enumerate(changes):
        end = changes[i+1][0] if i+1 < len(changes) else pressure[-1][0]
        root = min(VIOLIN, key=lambda p: abs(p-note))
        raw, rate = sample(VIOLIN[root])
        span = slice(round(at*RATE), round((end+overlap)*RATE))
        u = t[span]-at
        pos = (1.45 + .39*i + u*2**((note-root)/12))*rate
        bow = np.interp(pos, np.arange(len(raw)), raw)
        fade = np.clip(np.minimum(u, end+overlap-at-u)/overlap, 0, 1)
        x[span] += bow*np.sin(fade*np.pi/2)/np.sqrt(np.mean(bow**2))
    # The upper harmonics bloom as bow pressure rises.
    soft = signal.sosfilt(signal.butter(2, 1550, fs=RATE, output='sos'), x)
    return swell*(soft + swell*(x-soft))


def tone(kind, pitch, length):
    t = np.arange(round(length*RATE))/RATE
    if kind == 'v':
        x = violin(pitch, t)
    else:
        bank = {76: 'pluck'} if kind == 'x' else PIANO
        root = min(bank, key=lambda p: abs(pitch-p))
        raw, rate = sample(bank[root])
        stretch = 2**((pitch-root)/12)
        if kind == 'air':
            # Overlap grains of the ringing strings, keeping the pitch intact.
            rng = np.random.default_rng(pitch)
            size = RATE*2
            x = np.zeros(len(t)+size)
            window = np.hanning(size)
            for i in range(0, len(t), size//4):
                start = rng.uniform(.75, 3.5)
                grain = np.interp((start+t[:size]*stretch)*rate, np.arange(len(raw)), raw)
                x[i:i+size] += window*grain
            x = x[:len(t)]
        else:
            x = np.interp(t*rate*stretch, np.arange(len(raw)), raw, right=0)
    top = {'p': 2400, 'air': 1350, 'v': 3100, 'x': 3400}[kind]
    x = signal.sosfilt(signal.butter(2, [70, top], fs=RATE, btype='bandpass', output='sos'), x)
    if kind != 'v':
        attack, release = {'air': (4,5), 'p': (.012,2.4), 'x': (.004,.45)}[kind]
        x *= np.sin(np.clip(np.minimum(t/attack, (length-t)/release),0,1)*np.pi/2)**2
    rms = np.sqrt(np.mean(x.reshape(-1, RATE//10)**2, axis=1))
    return x / max(rms)


def render(name, notes):
    n = round((max(at+length for at, _, _, _, length, _ in notes)+6)*RATE)
    mix = np.zeros((n, 2))
    for at, kind, pitch, gain, length, pan in notes:
        x = tone(kind, pitch, length)
        start = round(at*RATE)
        mix[start:start+len(x)] += gain*x[:,None]*np.sqrt([1-pan,1+pan])
    # Diffuse stereo tail with a little pre-delay and a darker late field.
    t = np.arange(6*RATE)/RATE
    rng = np.random.default_rng(19)
    for channel in range(2):
        impulse = rng.normal(size=len(t))*np.exp(-1.17*t)*np.clip((t-.045)*12,0,1)
        impulse = signal.sosfilt(signal.butter(2, 3300, fs=RATE, output='sos'), impulse)
        impulse /= np.linalg.norm(impulse)
        mix[:,channel] += .39*signal.fftconvolve(mix[:,channel], impulse)[:n]
    mix[-RATE:] *= np.linspace(1,0,RATE)[:,None]
    mix *= min(.19, .78/abs(mix).max())
    dest = OUT / (name+'.ogg')
    sf.write(dest, mix, RATE, subtype='VORBIS')
    audio, _ = sf.read(dest)
    print(name, round(n/RATE, 1), 'peak and RMS dB', np.round(20*np.log10(
        [abs(audio).max(), np.sqrt(np.mean(audio**2))]), 1))


if __name__ == '__main__':
    if '--fetch' in sys.argv:
        fetch()
    OUT.mkdir(parents=True, exist_ok=True)
    for title, score in PIECES.items():
        render(title, score)
