#!/usr/bin/env python3
"""Pad Studio sounds for JunStudio's built-in synth (component aumu/pdst/JunS).

Single source of truth. Writes:
  JunStudio/Engine/PadSynthPresets.swift      oscillator recipes the synth plays
  JunStudio/Resources/Patches/ps-*.json        single sounds + layer/split sets (sampled pianos use the Apple sampler)

Usage: python3 scripts/make-padstudio.py
"""
import base64
import json
import math
import os
import plistlib
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCH_DIR = os.path.join(ROOT, "JunStudio/Resources/Patches")
SWIFT_OUT = os.path.join(ROOT, "JunStudio/Engine/PadSynthPresets.swift")

# Synth parameter order (PadParam in PadSynth.swift). All values 0...1.
PARAMS = ["cutoff", "resonance", "attack", "release", "chorus", "motion"]

# osc: (wave, octave, cents, gain) · dec: decay seconds · sus: sustain 0...1
# rate: motion LFO Hz · rbeat: motion LFO period in beats (follows song tempo)
# p: synth params + volume / reverb / delay / shimmer (engine sends)
PRESETS = [
    # 패드
    dict(name="Warm Pad", cat="pad", osc=[("saw", 0, -7, .5), ("saw", 0, 7, .5), ("triangle", -1, 0, .4)], dec=1, sus=1,
         p=dict(volume=.8, cutoff=.42, resonance=.1, attack=.55, release=.6, chorus=.5, motion=.25, delay=.15, reverb=.6, shimmer=.1)),
    dict(name="Shimmer Pad", cat="pad", osc=[("triangle", 0, -5, .6), ("triangle", 0, 5, .6), ("sine", 1, 0, .2)], dec=1, sus=1,
         p=dict(volume=.8, cutoff=.6, resonance=.05, attack=.6, release=.7, chorus=.4, motion=.15, delay=.25, reverb=.8, shimmer=.7)),
    dict(name="Analog Swell", cat="pad", osc=[("saw", 0, -12, .45), ("saw", 0, 0, .45), ("saw", 0, 12, .45)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.35, resonance=.3, attack=.75, release=.65, chorus=.6, motion=.6, delay=.1, reverb=.55, shimmer=0)),
    dict(name="Soft Air", cat="pad", osc=[("sine", 0, 0, .7), ("triangle", 1, 4, .2)], dec=1, sus=1,
         p=dict(volume=.85, cutoff=.6, resonance=0, attack=.65, release=.75, chorus=.3, motion=.2, delay=.2, reverb=.75, shimmer=.3)),
    dict(name="Cathedral Pad", cat="pad", osc=[("sine", 0, 0, .6), ("triangle", 1, 0, .25), ("sine", -1, 0, .3)], dec=1, sus=1,
         p=dict(volume=.8, cutoff=.55, resonance=0, attack=.7, release=.85, chorus=.3, motion=.1, delay=.2, reverb=1, shimmer=.5)),
    dict(name="String Pad", cat="strings", osc=[("saw", 0, -10, .4), ("saw", 0, 0, .4), ("saw", 0, 10, .4), ("triangle", 1, 0, .1)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.45, resonance=.05, attack=.5, release=.55, chorus=.7, motion=.15, delay=.05, reverb=.55, shimmer=.05)),
    dict(name="Choir Pad", cat="pad", osc=[("triangle", 0, -6, .6), ("triangle", 0, 6, .6), ("sine", 1, 0, .2)], dec=1, sus=1, rate=.25,
         p=dict(volume=.85, cutoff=.32, resonance=.45, attack=.5, release=.6, chorus=.6, motion=.3, delay=.1, reverb=.7, shimmer=.15)),
    dict(name="Glass Pad", cat="pad", osc=[("square", 0, -3, .25), ("sine", 1, 3, .4), ("sine", 2, 0, .15)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.65, resonance=.2, attack=.45, release=.7, chorus=.5, motion=.2, delay=.3, reverb=.75, shimmer=.4)),
    dict(name="Pulse Pad", cat="pad", osc=[("saw", 0, -6, .5), ("saw", 0, 6, .5)], dec=1, sus=1, rbeat=1,
         p=dict(volume=.75, cutoff=.35, resonance=.4, attack=.3, release=.5, chorus=.4, motion=.8, delay=.35, reverb=.5, shimmer=.1)),
    # 앰비언트
    dict(name="Prayer Ambient", cat="pad", osc=[("sine", 0, 0, .6), ("triangle", -1, 0, .3), ("sine", 1, 5, .1)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.38, resonance=0, attack=.85, release=.9, chorus=.4, motion=.2, delay=.2, reverb=.9, shimmer=.35)),
    dict(name="Dark Drone", cat="drone", osc=[("saw", -1, 0, .45), ("saw", -1, 8, .45), ("sine", -2, 0, .4)], dec=1, sus=1, rate=.07,
         p=dict(volume=.75, cutoff=.22, resonance=.2, attack=.8, release=.8, chorus=.3, motion=.35, delay=.1, reverb=.7, shimmer=0)),
    dict(name="Swell Riser", cat="pad", osc=[("saw", 0, -8, .4), ("saw", 0, 8, .4), ("triangle", 1, 0, .2)], dec=1, sus=1, rate=.05,
         p=dict(volume=.75, cutoff=.5, resonance=.15, attack=1, release=.8, chorus=.5, motion=.4, delay=.2, reverb=.85, shimmer=.6)),
    dict(name="Ambient Keys", cat="ep", osc=[("triangle", 0, 0, .6), ("sine", 1, 0, .25)], dec=3, sus=.1,
         p=dict(volume=.8, cutoff=.55, resonance=0, attack=.05, release=.5, chorus=.3, motion=0, delay=.5, reverb=.85, shimmer=.5)),
    # 건반
    dict(name="Electric Keys", cat="ep", osc=[("sine", 0, 0, .7), ("sine", 1, 3, .25), ("triangle", 2, 0, .06)], dec=1.8, sus=.25,
         p=dict(volume=.8, cutoff=.7, resonance=0, attack=.02, release=.25, chorus=.45, motion=0, delay=.15, reverb=.35, shimmer=0)),
    dict(name="Felt Piano", cat="piano", osc=[("triangle", 0, 0, .7), ("sine", 1, 0, .15)], dec=1.2, sus=.12,
         p=dict(volume=.85, cutoff=.5, resonance=0, attack=.03, release=.3, chorus=.1, motion=0, delay=.1, reverb=.5, shimmer=0)),
    dict(name="Bright Piano", cat="piano", osc=[("triangle", 0, 0, .6), ("saw", 0, 2, .15), ("sine", 1, 0, .2), ("sine", 2, 0, .05)], dec=2.2, sus=.1,
         p=dict(volume=.8, cutoff=.7, resonance=0, attack=.01, release=.3, chorus=.05, motion=0, delay=.05, reverb=.35, shimmer=0)),
    dict(name="Wurli Keys", cat="ep", osc=[("square", 0, 0, .35), ("sine", 0, 0, .5), ("sine", 1, 0, .15)], dec=1.4, sus=.3,
         p=dict(volume=.75, cutoff=.45, resonance=.15, attack=.02, release=.25, chorus=.35, motion=0, delay=.1, reverb=.3, shimmer=0)),
    dict(name="Bell Keys", cat="ep", osc=[("sine", 0, 0, .5), ("sine", 2, 0, .25), ("sine", 2, 386, .12)], dec=2.5, sus=0,
         p=dict(volume=.8, cutoff=.75, resonance=0, attack=.01, release=.5, chorus=.2, motion=0, delay=.3, reverb=.6, shimmer=.3)),
    # 오르간
    dict(name="Gospel Organ", cat="organ", osc=[("sine", -1, 0, .45), ("sine", 0, 0, .5), ("sine", 0, 702, .3), ("sine", 1, 0, .35), ("sine", 2, 0, .15)],
         dec=1, sus=1, rate=6,
         p=dict(volume=.7, cutoff=.8, resonance=0, attack=.01, release=.1, chorus=.5, motion=.05, delay=0, reverb=.25, shimmer=0)),
    dict(name="Soft Organ", cat="organ", osc=[("sine", 0, 0, .6), ("sine", 1, 0, .3), ("triangle", -1, 0, .25)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.5, resonance=0, attack=.15, release=.3, chorus=.4, motion=0, delay=.05, reverb=.45, shimmer=0)),
    # 신스
    dict(name="Pluck", cat="synth-lead", osc=[("saw", 0, -5, .5), ("square", 0, 5, .25)], dec=.35, sus=0,
         p=dict(volume=.75, cutoff=.55, resonance=.25, attack=.01, release=.3, chorus=.3, motion=0, delay=.45, reverb=.45, shimmer=.1)),
    dict(name="Bright Lead", cat="synth-lead", osc=[("saw", 0, -4, .5), ("saw", 0, 4, .5), ("square", -1, 0, .25)], dec=.2, sus=.8,
         p=dict(volume=.7, cutoff=.75, resonance=.2, attack=.02, release=.2, chorus=.2, motion=0, delay=.3, reverb=.35, shimmer=0)),
    dict(name="Supersaw", cat="synth-lead", osc=[("saw", 0, -25, .3), ("saw", 0, -12, .3), ("saw", 0, 0, .3), ("saw", 0, 12, .3), ("saw", 0, 25, .3)],
         dec=1, sus=1,
         p=dict(volume=.7, cutoff=.7, resonance=.1, attack=.05, release=.35, chorus=.5, motion=0, delay=.25, reverb=.5, shimmer=.2)),
    dict(name="Synth Brass", cat="synth-lead", osc=[("saw", 0, -6, .5), ("saw", 0, 6, .5), ("square", -1, 0, .2)], dec=.6, sus=.7,
         p=dict(volume=.7, cutoff=.4, resonance=.25, attack=.12, release=.25, chorus=.3, motion=0, delay=.1, reverb=.35, shimmer=0)),
    dict(name="Soft Lead", cat="synth-lead", osc=[("triangle", 0, 0, .7), ("sine", 1, 0, .2)], dec=.3, sus=.9,
         p=dict(volume=.8, cutoff=.55, resonance=.1, attack=.06, release=.35, chorus=.4, motion=0, delay=.4, reverb=.5, shimmer=.1)),
    # 베이스
    dict(name="Sub Bass", cat="synth-bass", osc=[("sine", -1, 0, .9), ("triangle", -1, 0, .2)], dec=1, sus=1,
         p=dict(volume=.85, cutoff=.3, resonance=0, attack=.03, release=.2, chorus=0, motion=0, delay=0, reverb=0, shimmer=0)),
    dict(name="Synth Bass", cat="synth-bass", osc=[("saw", -1, 0, .6), ("square", -2, 0, .35)], dec=.4, sus=.6,
         p=dict(volume=.75, cutoff=.3, resonance=.35, attack=.01, release=.15, chorus=0, motion=0, delay=0, reverb=.1, shimmer=0)),
    dict(name="Analog Bass", cat="synth-bass", osc=[("saw", -1, 0, .5), ("square", -1, -5, .3), ("sine", -2, 0, .4)], dec=.5, sus=.5,
         p=dict(volume=.75, cutoff=.25, resonance=.5, attack=.01, release=.15, chorus=0, motion=0, delay=0, reverb=.05, shimmer=0)),
    dict(name="808 Sub", cat="synth-bass", osc=[("sine", -1, 0, .9), ("triangle", -1, 0, .15)], dec=1.5, sus=0,
         p=dict(volume=.85, cutoff=.35, resonance=0, attack=.01, release=.4, chorus=0, motion=0, delay=0, reverb=0, shimmer=0)),
    # 추가: 스트링·브라스
    dict(name="Slow Strings", cat="strings", osc=[("saw", 0, -8, .4), ("saw", 0, 0, .4), ("saw", 0, 8, .4), ("triangle", -1, 0, .2)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.4, resonance=.05, attack=.7, release=.7, chorus=.6, motion=.1, delay=.05, reverb=.7, shimmer=.1)),
    dict(name="Bright Strings", cat="strings", osc=[("saw", 0, -6, .45), ("saw", 0, 6, .45), ("square", 1, 0, .1)], dec=1, sus=1,
         p=dict(volume=.7, cutoff=.6, resonance=.1, attack=.35, release=.5, chorus=.5, motion=.05, delay=.05, reverb=.55, shimmer=.05)),
    dict(name="Low Strings", cat="strings", osc=[("saw", -1, -6, .45), ("saw", -1, 6, .45), ("saw", 0, 0, .25)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.3, resonance=.05, attack=.45, release=.55, chorus=.4, motion=.05, delay=0, reverb=.6, shimmer=0)),
    dict(name="Shimmer Strings", cat="strings", osc=[("saw", 0, -9, .35), ("saw", 0, 9, .35), ("triangle", 1, 0, .25)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.5, resonance=.05, attack=.6, release=.75, chorus=.6, motion=.15, delay=.2, reverb=.8, shimmer=.6)),
    dict(name="Horn Swell", cat="synth-lead", osc=[("saw", 0, -6, .5), ("saw", 0, 6, .5), ("triangle", -1, 0, .3)], dec=.8, sus=.85,
         p=dict(volume=.7, cutoff=.35, resonance=.15, attack=.45, release=.4, chorus=.3, motion=0, delay=.05, reverb=.55, shimmer=0)),
    # 추가: 오르간·EP
    dict(name="Rock Organ", cat="organ", osc=[("sine", -1, 0, .4), ("sine", 0, 0, .5), ("sine", 0, 702, .35), ("sine", 1, 0, .35), ("square", 1, 0, .08)],
         dec=1, sus=1, rate=6.5,
         p=dict(volume=.7, cutoff=.85, resonance=0, attack=.01, release=.08, chorus=.6, motion=.05, delay=0, reverb=.2, shimmer=0)),
    dict(name="Church Organ", cat="organ", osc=[("sine", -1, 0, .5), ("sine", 0, 0, .5), ("sine", 1, 0, .4), ("square", 0, 0, .12), ("sine", 2, 0, .15)],
         dec=1, sus=1,
         p=dict(volume=.7, cutoff=.6, resonance=0, attack=.1, release=.35, chorus=.1, motion=0, delay=0, reverb=.8, shimmer=0)),
    dict(name="Tine EP", cat="ep", osc=[("sine", 0, 0, .7), ("sine", 2, 4, .12), ("triangle", 3, 0, .04)], dec=2.5, sus=.2,
         p=dict(volume=.8, cutoff=.7, resonance=0, attack=.01, release=.3, chorus=.5, motion=0, delay=.15, reverb=.35, shimmer=0)),
    dict(name="Dark EP", cat="ep", osc=[("sine", 0, 0, .75), ("triangle", 1, 0, .15)], dec=2, sus=.3,
         p=dict(volume=.85, cutoff=.35, resonance=0, attack=.02, release=.3, chorus=.4, motion=0, delay=.1, reverb=.45, shimmer=0)),
    dict(name="Glass Bells", cat="ep", osc=[("sine", 1, 0, .5), ("sine", 3, 0, .2), ("sine", 2, 702, .1)], dec=3, sus=0,
         p=dict(volume=.7, cutoff=.8, resonance=0, attack=.01, release=.6, chorus=.3, motion=0, delay=.35, reverb=.75, shimmer=.4)),
    # 추가: 신스·패드
    dict(name="Poly Synth", cat="synth-lead", osc=[("saw", 0, -8, .45), ("saw", 0, 8, .45), ("square", -1, 0, .2)], dec=.5, sus=.7,
         p=dict(volume=.7, cutoff=.55, resonance=.15, attack=.03, release=.3, chorus=.9, motion=0, delay=.2, reverb=.45, shimmer=0)),
    dict(name="Chime Pluck", cat="synth-lead", osc=[("triangle", 1, 0, .5), ("sine", 2, 0, .2), ("square", 0, 3, .1)], dec=.5, sus=0,
         p=dict(volume=.7, cutoff=.7, resonance=.1, attack=.01, release=.4, chorus=.3, motion=0, delay=.5, reverb=.6, shimmer=.3)),
    dict(name="Juno Pad", cat="pad", osc=[("saw", 0, -10, .45), ("saw", 0, 10, .45), ("square", -1, 0, .2)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.45, resonance=.1, attack=.5, release=.6, chorus=1, motion=.15, delay=.1, reverb=.6, shimmer=.1)),
    dict(name="Ocean Pad", cat="pad", osc=[("sine", 0, 0, .6), ("triangle", 0, 7, .4), ("sine", -1, 0, .3)], dec=1, sus=1, rate=.05,
         p=dict(volume=.8, cutoff=.45, resonance=.1, attack=.75, release=.85, chorus=.5, motion=.6, delay=.25, reverb=.85, shimmer=.3)),
    dict(name="Bright Hope Pad", cat="pad", osc=[("saw", 0, -6, .4), ("triangle", 0, 6, .4), ("sine", 1, 0, .25)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.65, resonance=.05, attack=.5, release=.7, chorus=.5, motion=.15, delay=.2, reverb=.75, shimmer=.5)),
]

# 샘플 피아노 (Resources/Pianos, scripts/fetch-pianos.sh). Apple 샘플러가 SF2를 연주한다.
GRAND, UPRIGHT = "YDP-GrandPiano-20160804.sf2", "UprightPianoKW-20220221.sf2"
SAMPLED = [
    dict(name="Grand Piano", cat="piano", sf2=GRAND, p=dict(volume=.9, delay=.05, reverb=.35, shimmer=0)),
    dict(name="Grand Piano Ambient", cat="piano", sf2=GRAND, p=dict(volume=.85, delay=.3, reverb=.85, shimmer=0)),
    dict(name="Upright Piano", cat="piano", sf2=UPRIGHT, p=dict(volume=.9, delay=.05, reverb=.45, shimmer=0)),
    dict(name="Upright Piano Ambient", cat="piano", sf2=UPRIGHT, p=dict(volume=.85, delay=.35, reverb=.85, shimmer=0)),
    # 무대용 (원본 템플릿 구성을 참고해 직접 만든 소리)
    dict(name="Concert Grand", cat="piano", osc=[("triangle", 0, 0, .6), ("saw", 0, 3, .12), ("sine", 1, 0, .25), ("sine", 2, 0, .06)], dec=2.8, sus=.08,
         p=dict(volume=.82, cutoff=.62, resonance=0, attack=.01, release=.35, chorus=.05, motion=0, delay=.05, reverb=.4, shimmer=0)),
    dict(name="Upright Keys", cat="piano", osc=[("triangle", 0, 0, .65), ("sine", 1, 0, .2), ("sine", 2, 0, .04)], dec=1.6, sus=.1,
         p=dict(volume=.8, cutoff=.5, resonance=0, attack=.01, release=.25, chorus=.05, motion=0, delay=.05, reverb=.3, shimmer=0)),
    dict(name="Stage EP", cat="ep", osc=[("sine", 0, 0, .65), ("sine", 1, 5, .3), ("square", 0, 0, .08)], dec=2, sus=.3,
         p=dict(volume=.78, cutoff=.62, resonance=.1, attack=.02, release=.3, chorus=.55, motion=0, delay=.2, reverb=.35, shimmer=0)),
    dict(name="Echo Keys", cat="ep", osc=[("triangle", 0, 0, .55), ("sine", 1, 0, .3), ("sine", 2, 0, .08)], dec=2.2, sus=.15,
         p=dict(volume=.75, cutoff=.55, resonance=0, attack=.02, release=.55, chorus=.35, motion=0, delay=.7, reverb=.7, shimmer=.3)),
    dict(name="Sanctuary Pad", cat="pad", osc=[("saw", 0, -9, .35), ("saw", 0, 9, .35), ("triangle", 0, 0, .4), ("sine", -1, 0, .3)], dec=1, sus=1,
         p=dict(volume=.8, cutoff=.38, resonance=.05, attack=.6, release=.75, chorus=.55, motion=.2, delay=.15, reverb=.8, shimmer=.35)),
    dict(name="Stack Pad", cat="pad", osc=[("saw", 0, -20, .28), ("saw", 0, -8, .28), ("saw", 0, 8, .28), ("saw", 0, 20, .28), ("saw", 1, 0, .12)],
         dec=1, sus=1,
         p=dict(volume=.7, cutoff=.5, resonance=.1, attack=.35, release=.55, chorus=.6, motion=.25, delay=.2, reverb=.65, shimmer=.2)),
    dict(name="Lofi Bass", cat="synth-bass", osc=[("triangle", -1, 0, .7), ("sine", -2, 0, .5), ("square", -1, 0, .08)], dec=.8, sus=.55,
         p=dict(volume=.85, cutoff=.22, resonance=.2, attack=.02, release=.2, chorus=0, motion=0, delay=0, reverb=.05, shimmer=0)),
    # 추가 소리 2차
    dict(name="Velvet Rhodes", cat="ep", osc=[("sine", 0, 0, .7), ("sine", 1, 0, .2), ("triangle", 0, 4, .15)], dec=2.4, sus=.25,
         p=dict(volume=.8, cutoff=.48, resonance=.05, attack=.02, release=.35, chorus=.5, motion=0, delay=.15, reverb=.4, shimmer=0)),
    dict(name="Dream Keys", cat="ep", osc=[("sine", 0, -4, .5), ("sine", 0, 4, .5), ("sine", 2, 0, .12)], dec=2.6, sus=.2,
         p=dict(volume=.78, cutoff=.6, resonance=0, attack=.03, release=.6, chorus=.7, motion=0, delay=.45, reverb=.7, shimmer=.35)),
    dict(name="Tape Piano", cat="piano", osc=[("triangle", 0, -6, .45), ("triangle", 0, 6, .45), ("sine", 1, 0, .15)], dec=1.8, sus=.1,
         p=dict(volume=.8, cutoff=.4, resonance=0, attack=.02, release=.3, chorus=.45, motion=0, delay=.1, reverb=.45, shimmer=0)),
    dict(name="Breath Pad", cat="pad", osc=[("sine", 0, 0, .55), ("triangle", 0, 6, .35), ("sine", 1, -4, .15)], dec=1, sus=1, rate=.08,
         p=dict(volume=.82, cutoff=.5, resonance=.05, attack=.75, release=.8, chorus=.45, motion=.35, delay=.2, reverb=.85, shimmer=.4)),
    dict(name="Night Pad", cat="pad", osc=[("saw", 0, -10, .35), ("saw", 0, 10, .35), ("sine", -1, 0, .35)], dec=1, sus=1, rate=.06,
         p=dict(volume=.78, cutoff=.26, resonance=.15, attack=.6, release=.8, chorus=.5, motion=.3, delay=.15, reverb=.75, shimmer=.15)),
    dict(name="Hymn Choir", cat="pad", osc=[("triangle", 0, -4, .5), ("triangle", 0, 4, .5), ("sine", -1, 0, .25)], dec=1, sus=1, rate=.2,
         p=dict(volume=.82, cutoff=.36, resonance=.35, attack=.45, release=.55, chorus=.55, motion=.25, delay=.05, reverb=.65, shimmer=.1)),
    dict(name="Cello Swell", cat="strings", osc=[("saw", -1, -6, .45), ("saw", -1, 6, .45), ("triangle", 0, 0, .15)], dec=1, sus=1,
         p=dict(volume=.75, cutoff=.35, resonance=.05, attack=.55, release=.55, chorus=.5, motion=.1, delay=.05, reverb=.55, shimmer=0)),
    dict(name="Flute Lead", cat="synth-lead", osc=[("sine", 0, 0, .75), ("triangle", 1, 0, .12)], dec=.3, sus=.9, rate=5,
         p=dict(volume=.78, cutoff=.6, resonance=0, attack=.08, release=.35, chorus=.2, motion=.08, delay=.35, reverb=.55, shimmer=.1)),
    dict(name="Sparkle Pluck", cat="synth-lead", osc=[("square", 1, 0, .3), ("sine", 2, 0, .3), ("triangle", 1, 5, .3)], dec=.5, sus=0,
         p=dict(volume=.72, cutoff=.7, resonance=.15, attack=.01, release=.4, chorus=.3, motion=0, delay=.55, reverb=.55, shimmer=.3)),
    dict(name="Round Bass", cat="synth-bass", osc=[("sine", -1, 0, .8), ("triangle", -1, 0, .3)], dec=.9, sus=.5,
         p=dict(volume=.85, cutoff=.28, resonance=.1, attack=.02, release=.18, chorus=0, motion=0, delay=0, reverb=0, shimmer=0)),
]

SPLIT = 60  # C4: left hand below, right hand from here
SETS = [
    ("Morning Light", [dict(s="Grand Piano"), dict(s="Warm Pad", over=dict(volume=.5))]),
    ("Piano & Strings", [dict(s="Grand Piano"), dict(s="String Pad", over=dict(volume=.55))]),
    ("Felt & Air", [dict(s="Upright Piano"), dict(s="Soft Air", over=dict(volume=.6))]),
    ("Keys & Shimmer", [dict(s="Electric Keys"), dict(s="Shimmer Pad", over=dict(volume=.5))]),
    ("Open Heaven", [dict(s="Cathedral Pad"), dict(s="Shimmer Pad", over=dict(volume=.45)), dict(s="Bell Keys", lo=72, over=dict(volume=.4))]),
    ("Prayer Room", [dict(s="Prayer Ambient"), dict(s="Upright Piano", over=dict(volume=.5, reverb=.75))]),
    ("Atmosphere Wash", [dict(s="Swell Riser", over=dict(attack=.75)), dict(s="Glass Pad", over=dict(volume=.45)), dict(s="Soft Air", over=dict(volume=.5))]),
    ("Ambient Lead Wash", [dict(s="Soft Lead"), dict(s="Prayer Ambient", over=dict(volume=.5))]),
    ("Pluck & Pad", [dict(s="Pluck"), dict(s="Warm Pad", over=dict(volume=.45))]),
    ("Pulse Drive", [dict(s="Pulse Pad", lo=SPLIT), dict(s="Sub Bass", hi=SPLIT - 1)]),
    ("Split - Bass | Piano", [dict(s="Sub Bass", hi=SPLIT - 1), dict(s="Grand Piano", lo=SPLIT)]),
    ("Split - Bass | Pad", [dict(s="Analog Bass", hi=SPLIT - 1), dict(s="Warm Pad", lo=SPLIT)]),
    ("Split - 808 | Pluck", [dict(s="808 Sub", hi=SPLIT - 1), dict(s="Pluck", lo=SPLIT), dict(s="Soft Air", lo=SPLIT, over=dict(volume=.45))]),
    ("Gospel Stack", [dict(s="Gospel Organ"), dict(s="Sub Bass", hi=SPLIT - 1, over=dict(volume=.6))]),
    ("Organ & Pad", [dict(s="Soft Organ"), dict(s="Cathedral Pad", over=dict(volume=.5))]),
    ("Anthem Build", [dict(s="Supersaw", lo=SPLIT), dict(s="String Pad", lo=SPLIT, over=dict(volume=.5)), dict(s="Sub Bass", hi=SPLIT - 1)]),
    ("Brass Hits", [dict(s="Synth Brass"), dict(s="Analog Bass", over=dict(volume=.5))]),
    ("Bell Choir", [dict(s="Bell Keys"), dict(s="Choir Pad", over=dict(volume=.6))]),
    ("Glass & Pulse", [dict(s="Glass Pad"), dict(s="Pulse Pad", over=dict(volume=.45))]),
    ("Dark Intro", [dict(s="Dark Drone"), dict(s="Ambient Keys", over=dict(volume=.6))]),
    ("Grand & Slow Strings", [dict(s="Grand Piano"), dict(s="Slow Strings", over=dict(volume=.5))]),
    ("Grand Ambient Wash", [dict(s="Grand Piano Ambient"), dict(s="Cathedral Pad", over=dict(volume=.45))]),
    ("Upright & Ocean", [dict(s="Upright Piano"), dict(s="Ocean Pad", over=dict(volume=.5))]),
    ("Grand & Juno", [dict(s="Grand Piano"), dict(s="Juno Pad", over=dict(volume=.45))]),
    ("Tine EP & Pad", [dict(s="Tine EP"), dict(s="Warm Pad", over=dict(volume=.45))]),
    ("Dark EP & Air", [dict(s="Dark EP"), dict(s="Soft Air", over=dict(volume=.55))]),
    ("Strings & Pad", [dict(s="Slow Strings"), dict(s="Warm Pad", over=dict(volume=.5))]),
    ("Shimmer Strings Wash", [dict(s="Shimmer Strings"), dict(s="Bright Hope Pad", over=dict(volume=.45))]),
    ("Church Organ & Strings", [dict(s="Church Organ"), dict(s="Low Strings", over=dict(volume=.5))]),
]

# 아르페지오 (synth 내장 아르페지에이터, 템포는 곡을 따름). mode: up/down/updown · rate: 1/8, 1/16, 1/8T
ARP_PARAMS = ["arpOn", "arpMode", "arpRate", "arpOctaves", "arpGate", "arpHalf"]   # PadParam 6...11
ARP_MODES = {"up": 0, "down": 1, "updown": 2}
ARP_RATES = {"1/8": 0, "1/16": 1, "1/8T": 2}


def arp(base, mode, rate, octaves, gate, **over):
    return dict(s=base, cat="arp", arp=dict(mode=mode, rate=rate, octaves=octaves, gate=gate), over=over)


ARP_PLUCK = arp("Pluck", "up", "1/16", 2, .5)
ARP_CHIME = arp("Chime Pluck", "updown", "1/8", 2, .6)
ARP_GLASS = arp("Glass Bells", "up", "1/8T", 2, .7)
ARP_JUNO = arp("Juno Pad", "up", "1/8", 2, .6, attack=.05, release=.25)
ARPS = [
    ("Arp Pluck 16th", ARP_PLUCK),
    ("Arp Chime 8th", ARP_CHIME),
    ("Arp Glass Triplet", ARP_GLASS),
    ("Arp Poly Down", arp("Poly Synth", "down", "1/16", 1, .4, release=.2)),
    ("Arp Soft Pulse", arp("Soft Lead", "up", "1/8", 1, .7, attack=.02)),
    ("Arp Bright Run", arp("Bright Lead", "updown", "1/16", 3, .35, delay=.3)),
    ("Arp Bell 16th", arp("Bell Keys", "up", "1/16", 2, .5)),
    ("Arp Juno 8th", ARP_JUNO),
]
SETS += [
    ("Arp Pluck & Warm Pad", [ARP_PLUCK, dict(s="Warm Pad", over=dict(volume=.45))]),
    ("Arp Chime & Ocean", [ARP_CHIME, dict(s="Ocean Pad", over=dict(volume=.5))]),
    ("Arp Glass & Cathedral", [ARP_GLASS, dict(s="Cathedral Pad", over=dict(volume=.45))]),
    ("Arp Juno & Strings", [ARP_JUNO, dict(s="Slow Strings", over=dict(volume=.5))]),
    # 원본 템플릿의 레이어 구성 방식(피아노 + 업라이트 + 패드 + 베이스 + 신스 패드)을 따른 세트
    ("Full Band Keys", [dict(s="Concert Grand", lo=SPLIT), dict(s="Upright Keys", lo=SPLIT, over=dict(volume=.45)),
                        dict(s="Sanctuary Pad", over=dict(volume=.5)), dict(s="Lofi Bass", hi=SPLIT - 1),
                        dict(s="Stack Pad", lo=SPLIT, over=dict(volume=.35))]),
    ("Grand & Sanctuary", [dict(s="Concert Grand"), dict(s="Sanctuary Pad", over=dict(volume=.5))]),
    ("Upright & Air", [dict(s="Upright Keys"), dict(s="Soft Air", over=dict(volume=.55))]),
    ("Stage EP & Pad", [dict(s="Stage EP"), dict(s="Warm Pad", over=dict(volume=.45))]),
    ("Echo Prayer", [dict(s="Echo Keys"), dict(s="Prayer Ambient", over=dict(volume=.55))]),
    ("Quiet Sanctuary", [dict(s="Felt Piano"), dict(s="Echo Keys", lo=SPLIT, over=dict(volume=.4)), dict(s="Sanctuary Pad", over=dict(volume=.5))]),
    ("Split - Lofi Bass | EP", [dict(s="Lofi Bass", hi=SPLIT - 1), dict(s="Stage EP", lo=SPLIT)]),
    ("Stack Anthem", [dict(s="Stack Pad"), dict(s="Supersaw", lo=SPLIT, over=dict(volume=.45)), dict(s="Lofi Bass", hi=SPLIT - 1)]),
    ("Still Waters", [dict(s="Sanctuary Pad"), dict(s="Glass Pad", over=dict(volume=.4)), dict(s="Ambient Keys", lo=72, over=dict(volume=.4))]),
    # 추가 세트 2차
    ("Worship Night Stack", [dict(s="Tape Piano", lo=SPLIT), dict(s="Velvet Rhodes", lo=SPLIT, over=dict(volume=.4)),
                             dict(s="Breath Pad", over=dict(volume=.5)), dict(s="Round Bass", hi=SPLIT - 1),
                             dict(s="Sparkle Pluck", lo=72, over=dict(volume=.3))]),
    ("Velvet Rhodes & Pad", [dict(s="Velvet Rhodes"), dict(s="Breath Pad", over=dict(volume=.5))]),
    ("Tape Piano & Night", [dict(s="Tape Piano"), dict(s="Night Pad", over=dict(volume=.5))]),
    ("Grand & Cello", [dict(s="Concert Grand"), dict(s="Cello Swell", over=dict(volume=.5))]),
    ("Dream Keys Wash", [dict(s="Dream Keys"), dict(s="Shimmer Pad", over=dict(volume=.45)), dict(s="Breath Pad", over=dict(volume=.45))]),
    ("Night Prayer", [dict(s="Night Pad"), dict(s="Echo Keys", lo=SPLIT, over=dict(volume=.45)), dict(s="Cello Swell", hi=SPLIT - 1, over=dict(volume=.5))]),
    ("Hymn & Organ", [dict(s="Soft Organ"), dict(s="Hymn Choir", over=dict(volume=.55))]),
    ("Hymn Strings", [dict(s="Hymn Choir"), dict(s="Cello Swell", over=dict(volume=.5)), dict(s="String Pad", over=dict(volume=.45))]),
    ("Sparkle & Stack", [dict(s="Sparkle Pluck"), dict(s="Stack Pad", over=dict(volume=.45))]),
    ("Flute & Air", [dict(s="Flute Lead"), dict(s="Soft Air", over=dict(volume=.55))]),
    ("Split - Round Bass | Rhodes", [dict(s="Round Bass", hi=SPLIT - 1), dict(s="Velvet Rhodes", lo=SPLIT)]),
    ("Split - Round Bass | Grand", [dict(s="Round Bass", hi=SPLIT - 1), dict(s="Concert Grand", lo=SPLIT)]),
]

# Mirrors SoundCategory.defaultButtons in JunStudioCore.
BUTTONS = {
    "piano": ["OCTAVE", "BRIGHT", "SOFT"], "ep": ["TREMOLO", "DRIVE", "OCTAVE"],
    "organ": ["LESLIE FAST", "DRIVE", "PERC"], "pad": ["MOD", "AIR", "LOW CUT"], "drone": ["MOD", "AIR", "LOW CUT"],
    "strings": ["OCTAVE", "AIR", "LOW CUT"], "arp": ["HALF TIME", "DELAY", "LOW CUT"],
    "synth-lead": ["OCTAVE", "GLIDE", "DELAY"], "synth-bass": ["OCTAVE", "DRIVE", "MONO"],
}
KEYS_BUS = {"piano", "ep", "organ"}
PADS_BUS = {"pad", "strings", "drone", "arp"}
BY_NAME = {p["name"]: p for p in PRESETS + SAMPLED}


def r(x, n=3):
    return round(float(x), n)


def layer_json(layer):
    pre = BY_NAME[layer["s"]]
    p = {**pre["p"], **layer.get("over", {})}
    cat = layer.get("cat", pre["cat"])
    if "sf2" in pre:
        component = {"type": "aumu", "subtype": "samp", "manufacturer": "appl"}
        state = {"sf2": pre["sf2"], "program": 0}
    else:
        component = {"type": "aumu", "subtype": "pdst", "manufacturer": "JunS"}
        state = {"preset": pre["name"], "params": {k: r(p[k]) for k in PARAMS}}
        if "arp" in layer:
            a = layer["arp"]
            state["params"].update(arpOn=1.0, arpMode=float(ARP_MODES[a["mode"]]), arpRate=float(ARP_RATES[a["rate"]]),
                                   arpOctaves=float(a["octaves"]), arpGate=r(a["gate"]), arpHalf=0.0)
    out = {
        "component": component,
        "state": base64.b64encode(plistlib.dumps(state, fmt=plistlib.FMT_BINARY)).decode(),
        "keyRange": [layer.get("lo", 0), layer.get("hi", 127)],
        "transpose": 0,
        "volumeDb": r(20 * math.log10(max(p["volume"], 1e-3)), 1),
        "reverbSend": r(p["reverb"], 2),
        "delaySend": r(p["delay"] * .8, 2),
        "buttons": BUTTONS[cat],
        "category": cat,
        "name": pre["name"],
    }
    # MOD (pads) speeds up the filter motion; LESLIE FAST (organ) deepens the chorus.
    if "sf2" in pre:
        pass
    elif BUTTONS[cat][0] == "MOD":
        out["buttonParams"] = {"0": {"parameter": PARAMS.index("motion"), "off": r(p["motion"]), "on": r(max(p["motion"], .7))}}
    elif BUTTONS[cat][0] == "HALF TIME":
        out["buttonParams"] = {"0": {"parameter": len(PARAMS) + ARP_PARAMS.index("arpHalf"), "off": 0.0, "on": 1.0}}
    elif BUTTONS[cat][0] == "LESLIE FAST":
        out["buttonParams"] = {"0": {"parameter": PARAMS.index("chorus"), "off": r(p["chorus"]), "on": 1.0}}
    return out, p, cat


def patch_json(name, layers):
    built = [layer_json(l) for l in layers]
    macros = []
    for i, (_, p, cat) in enumerate(built):
        # Knob 8 SYNTH TONE moves the cutoff around this layer's own value (knob centre = the patch as designed).
        if cat in KEYS_BUS or "cutoff" not in p:
            continue
        c = p["cutoff"]
        d = min(c, 1 - c, .4)
        if d > .01:
            macros.append({"knob": 8, "layer": i, "parameter": PARAMS.index("cutoff"), "min": r(c - d), "max": r(c + d)})
    shimmer = max([p["shimmer"] for _, p, cat in built if cat in PADS_BUS] or [0])
    knob_defaults = {"4": r(shimmer)}
    if macros:
        knob_defaults["8"] = 0.5
    return {
        "name": name,
        "category": built[0][2],
        "layers": [b[0] for b in built],
        "macros": macros,
        "knobDefaults": knob_defaults,
    }


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def swift_float(x):
    s = repr(float(x))
    return s


def write_swift():
    lines = [
        "// Generated by scripts/make-padstudio.py. Do not edit; change the script and run it again.",
        "",
        "extension PadPresets {",
        "    static let all: [PadPreset] = [",
    ]
    for p in PRESETS:
        oscs = ", ".join(f".init(.{w}, {swift_float(o)}, {swift_float(c)}, {swift_float(g)})" for w, o, c, g in p["osc"])
        defaults = ", ".join(swift_float(p["p"][k]) for k in PARAMS)
        lines.append(
            f'        PadPreset(name: "{p["name"]}", oscs: [{oscs}], decay: {swift_float(p["dec"])}, sustain: {swift_float(p["sus"])},'
            f' rate: {swift_float(p.get("rate", .12))}, rateBeats: {swift_float(p.get("rbeat", 0))}, defaults: [{defaults}]),'
        )
    lines += ["    ]", "}", ""]
    with open(SWIFT_OUT, "w") as f:
        f.write("\n".join(lines))


def main():
    singles = PRESETS + SAMPLED
    names = [p["name"] for p in singles] + [n for n, _ in SETS + ARPS]
    assert len(set(names)) == len(names), "duplicate names"
    for p in PRESETS:
        assert 1 <= len(p["osc"]) <= 8 and p["cat"] in BUTTONS, p["name"]
        assert all(0 <= p["p"][k] <= 1 for k in p["p"]), p["name"]
    for f in os.listdir(PATCH_DIR):
        if f.startswith("ps-") and f.endswith(".json"):
            os.remove(os.path.join(PATCH_DIR, f))
    for p in singles:
        write(f"ps-{slug(p['name'])}.json", patch_json(p["name"], [dict(s=p["name"])]))
    for name, layer in ARPS:
        write(f"ps-{slug(name)}.json", patch_json(name, [layer]))
    for name, layers in SETS:
        write(f"ps-set-{slug(name)}.json", patch_json(name, layers))
    write_swift()
    print(f"{len(singles)} sounds + {len(ARPS)} arps + {len(SETS)} sets -> {os.path.relpath(PATCH_DIR, ROOT)}; presets -> {os.path.relpath(SWIFT_OUT, ROOT)}")


def write(fname, obj):
    with open(os.path.join(PATCH_DIR, fname), "w") as f:
        json.dump(obj, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    main()
