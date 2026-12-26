"""Tide stations and their harmonic constituents."""
from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Constituent:
    name: str
    amplitude: float  # metres
    phase: float  # degrees
    speed: float  # degrees per hour


@dataclass(frozen=True, slots=True)
class Station:
    id: str
    name: str
    datum: float
    constituents: tuple[Constituent, ...]
