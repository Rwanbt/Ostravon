"""Dynamic budget for detailed reflections, with hysteresis and crossfade.

Only K sources may own detailed (ray-traced) reflections. Every other source keeps
its direct path (distance, occlusion, transmission, air absorption): this selector
never silences a source, it only decides who gets the expensive reflected field.
"""
from dataclasses import dataclass, field
import json
import math
import sys

DEFAULT_MARGIN_DB = 3.0
DEFAULT_HOLD_S = 0.5
DEFAULT_FADE_S = 0.25
IMPORTANCE_RANGE_DB = 12.0  # importance 1.0 is worth +12 dB of audibility
OCCLUDED_PENALTY_DB = 6.0
MIN_DISTANCE_M = 1.0
# Kept identical to DT in test_reflection_budget.py: both consume the same vectors.
DT = 1 / 60
LCG_MULTIPLIER = 6364136223846793005
LCG_INCREMENT = 1442695040888963407
LCG_SEED = 0x2545F4914F6CDD1D
SEED = 2026
# WHY the seed advances per tick: every frame draws its own independent source set.
SEED_STEP = 1315423911
# Parity vector sizes: TICKS frames, up to MAX_SOURCES sources, DRAWS_PER_SOURCE draws each.
TICKS = 1000
MAX_SOURCES = 12
DRAWS_PER_SOURCE = 4
# Slot states: a released slot stays in OUTGOING, i.e. reserved, until it is silent.
IDLE = 0
RISING = 1
OUTGOING = 2


@dataclass(frozen=True)
class Source:
    id: int
    distance_m: float
    level_db: float
    importance: float = 0.0
    occluded: bool = False


@dataclass
class _Slot:
    weight: float = 0.0
    target: float = 0.0
    challenge_s: float = 0.0
    settle_s: float = 0.0
    state: int = IDLE


def audibility_db(source: Source) -> float:
    """Inverse-square estimate plus perceptual/gameplay weighting; ordering only, not SPL."""
    for value in (source.distance_m, source.level_db, source.importance):
        if not math.isfinite(value):
            raise ValueError(f"Non-finite source field for {source.id}")
    if not 0.0 <= source.importance <= 1.0:
        raise ValueError(f"importance outside [0, 1] for {source.id}")
    score = source.level_db - 20.0 * math.log10(max(source.distance_m, MIN_DISTANCE_M))
    score += IMPORTANCE_RANGE_DB * source.importance
    return score - (OCCLUDED_PENALTY_DB if source.occluded else 0.0)


@dataclass
class ReflectionBudget:
    budget: int
    margin_db: float = DEFAULT_MARGIN_DB
    hold_s: float = DEFAULT_HOLD_S
    fade_s: float = DEFAULT_FADE_S
    # WHY: backends apply per-source config changes asynchronously (Nexus re-reads a
    # player's config every 15 frames on its own phase); a released slot keeps its
    # reservation this long so native work never overlaps beyond the budget.
    settle_s: float = 0.0
    # WHY an integer ceiling and not a runtime flag: the peak paying count is the only thing
    # the backend ever observes, so binding it at construction makes budget+1 the whole
    # option and removes any way to reach budget+2. None means strict (ceiling = budget).
    enabled_ceiling: int | None = None
    _ceiling: int = field(init=False, repr=False)
    _slots: dict[int, _Slot] = field(default_factory=dict)

    def __post_init__(self) -> None:
        if self.enabled_ceiling is None:
            object.__setattr__(self, "_ceiling", self.budget)
        else:
            object.__setattr__(self, "_ceiling", self.enabled_ceiling)
        invalid = (self.budget < 0 or self.margin_db < 0 or self.hold_s < 0 or self.fade_s <= 0
                   or self.settle_s < 0 or not self.budget <= self._ceiling <= self.budget + 1)
        if invalid:
            raise ValueError("budget, margin, hold and settle must be >= 0, fade > 0, "
                             "enabled_ceiling within [budget, budget + 1]")

    def update(self, sources: list[Source], dt: float) -> dict[int, float]:
        """Advance one tick; returns reflection weight per source id (0 = direct only)."""
        if not math.isfinite(dt) or dt < 0:
            raise ValueError("dt must be finite and >= 0")
        scores = {s.id: audibility_db(s) for s in sources}
        if len(scores) != len(sources):
            raise ValueError("Duplicate source id")
        return self.update_scores(scores, dt)

    def update_scores(self, scores: dict[int, float], dt: float) -> dict[int, float]:
        """Advance one tick from audibility scores; mirrors update() in reflection_budget.gd.

        WHY scores as the interface: ranking only needs dB values, so the port receives
        exactly what the selector consumes.
        """
        for gone in [i for i in self._slots if i not in scores]:
            del self._slots[gone]
        for source_id in scores:
            self._slots.setdefault(source_id, _Slot())
        for slot in self._slots.values():
            if slot.target == 0.0 and slot.state == RISING:
                slot.state = IDLE  # released before its fade-in ever started
        self._retarget(scores, dt)
        self._advance(dt)
        return {i: self._slots[i].weight for i in scores}

    def _retarget(self, scores: dict[int, float], dt: float) -> None:
        rank = sorted(scores, key=lambda i: (-scores[i], i))
        incumbents = [i for i in rank if self._slots[i].target > 0]
        challengers = [i for i in rank if self._slots[i].target == 0]
        while len(incumbents) > self.budget:
            self._drop(incumbents.pop())
        for challenger in challengers:
            slot = self._slots[challenger]
            if len(incumbents) < self.budget:
                slot.target, slot.challenge_s = 1.0, 0.0
                incumbents.append(challenger)
                continue
            weakest = min(incumbents, key=lambda i: (scores[i], -i), default=None)
            if weakest is None or scores[challenger] < scores[weakest] + self.margin_db:
                slot.challenge_s = 0.0
                continue
            slot.challenge_s += dt
            if slot.challenge_s >= self.hold_s:
                self._drop(weakest)
                incumbents.remove(weakest)
                slot.target, slot.challenge_s = 1.0, 0.0
                incumbents.append(challenger)

    def _drop(self, source_id: int) -> None:
        """Release one slot, preferring the incumbent so hysteresis always wins."""
        self._slots[source_id].target = 0.0

    def _advance(self, dt: float) -> None:
        step = dt / self.fade_s
        for slot in self._slots.values():
            if slot.target > 0.0:
                slot.state = RISING
            elif slot.weight > 0.0:
                slot.weight = max(0.0, slot.weight - step)
                slot.state = OUTGOING
            elif slot.settle_s > 0.0:
                slot.state = OUTGOING
            else:
                slot.state = IDLE
        for source_id, slot in self._slots.items():
            if slot.state == OUTGOING:
                # WHY settle only after release: the backend needs those extra frames to
                # drop the released source's own reflection cost.
                slot.settle_s = max(0.0, slot.settle_s - dt) if slot.weight == 0.0 else self.settle_s
            elif slot.state == RISING and self._may_start(source_id):
                slot.weight = min(1.0, slot.weight + step)

    def _may_start(self, source_id: int) -> bool:
        """Whether a selected slot may advance its fade-in on this tick.

        WHY strict: fading and settling slots already spend the budget, so a zero-cost
        slot waits for one to clear; the price is up to fade+settle of extra latency.
        A raised ceiling lets a newcomer start over one released incumbent, but only while
        the paying count plus itself still fits the ceiling: that is what bounds the
        transient at budget+1 and makes budget+2 unreachable.
        """
        others = sum(1 for i, s in self._slots.items() if i != source_id and paying(s))
        if others + 1 > self._ceiling:
            return False
        # WHY measure against the ceiling rather than the budget: the released slots that
        # hold a reservation are already counted, so subtracting them again would let a
        # second newcomer open a transient on the same tick.
        room = others - (self._ceiling - self.budget) * (others - _selected(self._slots, source_id))
        return room < self.budget


def paying(slot: _Slot) -> bool:
    return slot.state in (RISING, OUTGOING)


def _selected(slots: dict[int, _Slot], source_id: int) -> int:
    """Slots selected other than `source_id`: with overlap they hold the reserve."""
    return sum(1 for i, s in slots.items() if i != source_id and s.target > 0.0)


@dataclass(frozen=True)
class AgitatedScenario:
    """Ring sources drifting radially 3-25 m on an 8 s period around a circling listener."""

    sources: int
    center_m: tuple[float, float] = (0.0, 0.0)
    radius_m: float = 14.0
    drift_m: float = 11.0
    period_s: float = 8.0
    listener_radius_m: float = 0.7
    listener_period_ticks: int = 240


@dataclass(frozen=True)
class RealisticScenario:
    """A few important sources on slow 2.5-4.5 s sweeps around a walking listener.

    WHY slow: the agitated drift re-ranks every source twice per second, so a run of
    budget 1 spends a third of its time without any detailed reflection; this layout
    keeps the same budget under the handoffs a game actually triggers.
    """

    sources: int = 32
    ring_m: float = 10.0
    sweep_s: tuple[float, float] = (2.5, 4.5)
    extent_m: tuple[float, float] = (2.0, 4.0)
    listener_m: tuple[float, float] = (3.0, 2.0)
    listener_x_s: float = 14.0
    listener_y_s: float = 19.0
    # Importance 1.0 is worth 12 dB and 0.5 is worth 6 dB, so these keep their reflections
    # while the nearest ring source passes close by.
    importance: tuple[float, ...] = (0.05, 1.0, 0.05, 0.05, 0.05, 0.5, 0.05, 0.05)


REALISTIC = RealisticScenario()
# WHY budget 1: a single slot turns every handoff into a transient, the case the raised
# ceiling exists for; a larger budget absorbs this layout inside the budget.
REALISTIC_BUDGET = 1
# WHY 2: the randomised vector runs at budget 2, so a burst of releases shows in the peak.
RANDOM_BUDGET = 2
# The two parity vectors, each with the budget its ceiling option is measured against. WHY a
# table and not one shared budget: the port replays each vector at its own budget, so a single
# reference budget would silently compare two different selectors.
VECTORS = {"random": RANDOM_BUDGET, "realistic": REALISTIC_BUDGET}
# WHY one step above the budget: the option is exactly "one extra source while handing off",
# so a selector can never be constructed with headroom for two.
OVERLAP_HEADROOM = 1
CEILINGS = {vector: {overlap: budget + (OVERLAP_HEADROOM if overlap else 0) for overlap in (False, True)}
            for vector, budget in VECTORS.items()}


def realistic_sources(tick: int, hz: int = 60, scenario: RealisticScenario = REALISTIC) -> list[Source]:
    """Slow gameplay-weighted layout; rendered by _realistic_scores() in nexus/load.gd."""
    # WHY this recurrence: the port can draw it too, because it keeps integer state only
    # and each draw takes the low 53 bits, which no int-to-double step can round.
    drawn = lcg(LCG_SEED, 2 * scenario.sources)
    sweeps = [scenario.sweep_s[0] + unit(drawn[2 * index]) * (scenario.sweep_s[1] - scenario.sweep_s[0])
              for index in range(scenario.sources)]
    extents = [scenario.extent_m[0] + unit(drawn[2 * index + 1]) * (scenario.extent_m[1] - scenario.extent_m[0])
               for index in range(scenario.sources)]
    listener_x = scenario.listener_m[0] * math.sin(2 * math.pi * tick / (scenario.listener_x_s * hz))
    listener_y = scenario.listener_m[1] * math.cos(2 * math.pi * tick / (scenario.listener_y_s * hz))
    result = []
    for index in range(scenario.sources):
        angle = 2 * math.pi * index / scenario.sources
        radius = scenario.ring_m + extents[index] * math.sin(2 * math.pi * tick / (sweeps[index] * hz) + angle)
        x, y = radius * math.cos(angle), radius * math.sin(angle)
        importance = scenario.importance[index % len(scenario.importance)]
        result.append(Source(index, max(MIN_DISTANCE_M, math.hypot(x - listener_x, y - listener_y)), 0.0, importance))
    return result


def agitated_sources(tick: int, hz: int, scenario: AgitatedScenario) -> list[Source]:
    """Load-probe layout; identical arithmetic to _agitated_scores() in nexus/load.gd."""
    result = []
    for index in range(scenario.sources):
        angle = 2 * math.pi * index / scenario.sources
        phase = tick / (scenario.period_s * hz) + index / scenario.sources
        radius = scenario.radius_m + scenario.drift_m * math.sin(2 * math.pi * phase)
        x = scenario.center_m[0] + radius * math.cos(angle)
        y = scenario.center_m[1] + radius * math.sin(angle)
        # WHY the modulo: the probe's listener drives the camera, which restarts per phase.
        listener_phase = 2 * math.pi * float(tick % scenario.listener_period_ticks) / scenario.listener_period_ticks
        listener_x = scenario.center_m[0] + scenario.listener_radius_m * math.cos(listener_phase)
        listener_y = scenario.center_m[1] + scenario.listener_radius_m * math.sin(listener_phase)
        result.append(Source(index, max(MIN_DISTANCE_M, math.hypot(x - listener_x, y - listener_y)), 0.0, 0.0))
    return result


def lcg(state: int, count: int) -> list[int]:
    """Next `count` draws of the shared generator, advanced from `state`."""
    drawn = []
    for _ in range(count):
        state = (state * LCG_MULTIPLIER + LCG_INCREMENT) % (1 << 64)
        drawn.append(state)
    return drawn


def unit(value: int) -> float:
    """One draw as a unit value; the low 63 bits keep it representable in GDScript."""
    return float((value & ((1 << 63) - 1)) >> 11) / float(1 << 53)


def _row(weights: dict[int, float], ceiling: int, ticks: int, expected: int) -> dict:
    active = sum(w > 0 for w in weights.values())
    return {"peak": active, "partial": sum(0 < w < 1 for w in weights.values()),
            "full": sum(w >= 1 for w in weights.values()), "over_budget": max(0, active - ceiling) / ticks,
            "active_sum": active, "size_mismatch": int(len(weights) != expected)}


def _vector(name: str, overlap: bool, ticks: int, frames) -> dict:
    """Replays frames(tick) -> scores and returns the counters the port must match.

    WHY the vector name selects the budget: the port builds one fixed budget per vector and
    varies only the ceiling, so the reference has to do the same or it replays another selector.
    """
    headroom = CEILINGS[name][overlap]
    budget = ReflectionBudget(VECTORS[name], 3.0, 0.5, 0.25, 0.3, headroom)
    counters = {"peak": 0, "partial": 0, "full": 0, "over_budget": 0.0, "active_sum": 0, "size_mismatch": 0}
    final: dict[int, float] = {}
    for tick in range(ticks):
        scores = frames(tick)
        weights = budget.update_scores(scores, DT)
        row = _row(weights, headroom, ticks, len(scores))
        counters["peak"] = max(counters["peak"], row["peak"])
        for key in ("partial", "full", "over_budget", "active_sum", "size_mismatch"):
            counters[key] += row[key]
        final = weights
    counters["mean"] = counters["active_sum"] / ticks
    return {"overlap": overlap, "budget": VECTORS[name], "ceiling": headroom, "counters": counters, "final": final}


def random_scores(tick: int) -> dict[int, float]:
    """One randomised frame from the shared stream; the port replays the same draws."""
    drawn = lcg(SEED + tick * SEED_STEP, MAX_SOURCES * DRAWS_PER_SOURCE + 1)
    scores = {}
    for index in range(int(unit(drawn[0]) * (MAX_SOURCES + 1))):
        base = 1 + index * DRAWS_PER_SOURCE
        distance = 0.5 + unit(drawn[base]) * 79.5
        level = -20.0 + unit(drawn[base + 1]) * 30.0
        occluded = unit(drawn[base + 3]) < 0.3
        scores[index] = audibility_db(Source(index, distance, level, unit(drawn[base + 2]), occluded))
    return scores


def reference_rows(overlap: bool, ticks: int) -> dict:
    """Randomised vector, drawn by the shared generator; the port replays the same draws."""
    return _vector("random", overlap, ticks, random_scores)


def realistic_rows(overlap: bool, ticks: int) -> dict:
    def frames(tick):
        return {source.id: audibility_db(source) for source in realistic_sources(tick)}

    return _vector("realistic", overlap, ticks, frames)


def main(argv: list[str]) -> int:
    """Export the vectors the GDScript test replays; that test never imports this module."""
    if not argv or argv[0] not in ("parity", "realistic"):
        return 2
    ticks = TICKS
    for argument in argv[1:]:
        if not argument.startswith("--ticks=") or not argument[8:].isdigit() or int(argument[8:]) <= 0:
            return 2
        ticks = int(argument[8:])
    if argv[0] == "realistic":
        frames = [[[source.id, audibility_db(source)] for source in realistic_sources(tick)] for tick in range(ticks)]
        runs = [realistic_rows(flag, ticks) for flag in (False, True)]
        print(json.dumps({"schema_version": 2, "ticks": ticks, "runs": runs, "frames": frames}))
        return 0
    print(json.dumps({"schema_version": 2, "seed": SEED, "ticks": ticks,
                      "runs": [reference_rows(flag, ticks) for flag in (False, True)]}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
