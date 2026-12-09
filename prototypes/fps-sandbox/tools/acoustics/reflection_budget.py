"""Dynamic budget for detailed reflections, with hysteresis and crossfade.

Only K sources may own detailed (ray-traced) reflections. Every other source keeps
its direct path (distance, occlusion, transmission, air absorption): this selector
never silences a source, it only decides who gets the expensive reflected field.
"""
from dataclasses import dataclass, field
import math

DEFAULT_MARGIN_DB = 3.0
DEFAULT_HOLD_S = 0.5
DEFAULT_FADE_S = 0.25
IMPORTANCE_RANGE_DB = 12.0  # importance 1.0 is worth +12 dB of audibility
OCCLUDED_PENALTY_DB = 6.0
MIN_DISTANCE_M = 1.0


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
    # player's config every 15 frames on its own phase); a released slot stays
    # reserved this long so native work never overlaps beyond the budget.
    settle_s: float = 0.0
    _slots: dict[int, _Slot] = field(default_factory=dict)

    def __post_init__(self) -> None:
        if self.budget < 0 or self.margin_db < 0 or self.hold_s < 0 or self.fade_s <= 0 or self.settle_s < 0:
            raise ValueError("budget, margin, hold and settle must be >= 0 and fade > 0")

    def update(self, sources: list[Source], dt: float) -> dict[int, float]:
        """Advance one tick; returns reflection weight per source id (0 = direct only).

        WHY strict budget: a fade-in starts only once a fading-out source has reached
        weight 0, so the number of sources with non-zero reflection cost never exceeds
        K. The price is up to fade_s of extra latency when a slot changes owner.
        """
        if not math.isfinite(dt) or dt < 0:
            raise ValueError("dt must be finite and >= 0")
        scores = {s.id: audibility_db(s) for s in sources}
        if len(scores) != len(sources):
            raise ValueError("Duplicate source id")
        for gone in [i for i in self._slots if i not in scores]:
            del self._slots[gone]
        for source_id in scores:
            self._slots.setdefault(source_id, _Slot())
        self._retarget(scores, dt)
        self._advance(dt)
        return {i: self._slots[i].weight for i in scores}

    def _retarget(self, scores: dict[int, float], dt: float) -> None:
        rank = sorted(scores, key=lambda i: (-scores[i], i))
        incumbents = [i for i in rank if self._slots[i].target > 0]
        challengers = [i for i in rank if self._slots[i].target == 0]
        while len(incumbents) > self.budget:
            self._slots[incumbents.pop()].target = 0.0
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
                self._slots[weakest].target = 0.0
                incumbents.remove(weakest)
                slot.target, slot.challenge_s = 1.0, 0.0
                incumbents.append(challenger)

    def _advance(self, dt: float) -> None:
        step = dt / self.fade_s
        for slot in self._slots.values():
            if slot.target == 0.0:
                if slot.weight > 0.0:
                    slot.weight = max(0.0, slot.weight - step)
                    slot.settle_s = self.settle_s
                else:
                    slot.settle_s = max(0.0, slot.settle_s - dt)
        active = sum(1 for slot in self._slots.values()
                     if slot.target == 0.0 and (slot.weight > 0.0 or slot.settle_s > 0.0))
        for slot in self._slots.values():
            if slot.target > 0.0:
                if slot.weight == 0.0 and active + self._rising() >= self.budget:
                    continue
                slot.weight = min(1.0, slot.weight + step)

    def _rising(self) -> int:
        return sum(1 for slot in self._slots.values() if slot.target > 0.0 and slot.weight > 0.0)
