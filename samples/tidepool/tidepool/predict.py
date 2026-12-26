"""Predict tide heights from a station's harmonic constituents."""
from __future__ import annotations

import math
from collections.abc import Iterator
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from enum import Enum

from .stations import Constituent, Station

EPOCH = datetime(2000, 1, 1, tzinfo=timezone.utc)
STEP = timedelta(minutes=6)


class Kind(Enum):
    HIGH = "high"
    LOW = "low"


@dataclass(frozen=True, slots=True)
class Tide:
    """One turn of the tide."""

    at: datetime
    height: float
    kind: Kind

    def __str__(self) -> str:
        return f"{self.at:%H:%M} {self.kind.value:<4} {self.height:+.2f} m"


@dataclass
class Predictor:
    station: Station
    step: timedelta = STEP
    _cache: dict[datetime, float] = field(default_factory=dict, repr=False)

    def height(self, at: datetime) -> float:
        """Height above datum, summed over every constituent."""
        if (known := self._cache.get(at)) is not None:
            return known
        hours = (at - EPOCH).total_seconds() / 3600
        total = self.station.datum + sum(
            wave(c, hours) for c in self.station.constituents
        )
        self._cache[at] = total
        return total

    def turns(self, start: datetime, days: int = 1) -> Iterator[Tide]:
        """Yield each high and low tide, in order."""
        end = start + timedelta(days=days)
        before, here = self.height(start), self.height(start + self.step)
        at = start + self.step
        while at < end:
            after = self.height(at + self.step)
            if before < here >= after:
                yield Tide(at, here, Kind.HIGH)
            elif before > here <= after:
                yield Tide(at, here, Kind.LOW)
            before, here = here, after
            at += self.step


def wave(c: Constituent, hours: float) -> float:
    # cos() wants radians; the published tables are in degrees.
    angle = math.radians(c.speed * hours - c.phase)
    return c.amplitude * math.cos(angle)


def table(station: Station, day: datetime) -> str:
    lines = [f"{station.name} ({station.id})"]
    lines += [str(tide) for tide in Predictor(station).turns(day)]
    return "\n".join(lines)
