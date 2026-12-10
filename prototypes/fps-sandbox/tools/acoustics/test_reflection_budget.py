import json
import math
import random
import subprocess
import sys
import unittest
from pathlib import Path

from reflection_budget import (AgitatedScenario, REALISTIC, ReflectionBudget, Source, agitated_sources,
                               audibility_db, realistic_sources)

DT = 1 / 60
# The parity test runs the reference module as a program, exactly as the GDScript
# test does, so both sides consume the same generator code.
PARITY_SOURCE = Path(__file__).with_name("reflection_budget.py").read_text(encoding="utf-8")
# Audibility of source 0 at frame 30 of the realistic and agitated layouts, pinned from the
# reference; frame 30 cancels every per-source offset, so only a drift of the generator shows.
SOURCE_MARKS = (-20.559305, -24.969988)


def run(budget, frames, ticks):
    weights = {}
    for tick in range(ticks):
        weights = budget.update(frames(tick), DT)
    return weights


class ReflectionBudgetTest(unittest.TestCase):
    def test_Select_LoudestWithinBudget_GetsReflections(self):
        sources = [Source(i, 10.0 + i, 0.0) for i in range(5)]
        weights = run(ReflectionBudget(2), lambda _: sources, 60)
        self.assertEqual({i for i, w in weights.items() if w > 0}, {0, 1})
        self.assertEqual(set(weights), set(range(5)), "unselected sources stay reported (direct only)")

    def test_Select_OscillatingScores_DoesNotFlap(self):
        budget = ReflectionBudget(1)
        changes, owner = 0, None
        for tick in range(600):
            wobble = 2.0 if tick % 20 < 10 else -2.0  # below the 3 dB margin
            weights = budget.update([Source(1, 10, 0.0), Source(2, 10, wobble)], DT)
            current = max(weights, key=weights.get)
            changes += owner is not None and current != owner
            owner = current
        self.assertEqual(changes, 0)

    def test_Select_SustainedChallenger_ReplacesAfterHold(self):
        budget = ReflectionBudget(1)
        run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 100, 0.0)], 60)
        weights = run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 2, 0.0)], 29)
        self.assertEqual(weights[2], 0.0, "hold time not yet elapsed")
        weights = run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 2, 0.0)], 60)
        self.assertEqual((weights[1], weights[2]), (0.0, 1.0))

    def test_Select_EqualScores_TieBreaksById(self):
        weights = run(ReflectionBudget(1), lambda _: [Source(7, 5, 0.0), Source(3, 5, 0.0)], 30)
        self.assertEqual(weights[3], 1.0)

    def test_Update_RandomScene_KeepsInvariants(self):
        rng = random.Random(2026)
        budget = ReflectionBudget(2)
        for _ in range(1000):
            sources = [Source(i, rng.uniform(0.5, 80), rng.uniform(-20, 10), rng.random(), rng.random() < 0.3)
                       for i in range(rng.randint(0, 12))]
            weights = budget.update(sources, DT)
            self.assertTrue(all(0.0 <= w <= 1.0 for w in weights.values()))
            self.assertLessEqual(sum(w > 0 for w in weights.values()), 2)
            self.assertEqual(set(weights), {s.id for s in sources})

    def test_Update_RemovedSource_IsForgotten(self):
        budget = ReflectionBudget(1)
        run(budget, lambda _: [Source(1, 1, 0.0)], 30)
        self.assertEqual(budget.update([], DT), {})
        self.assertAlmostEqual(budget.update([Source(1, 1, 0.0)], DT)[1], DT / 0.25,
                               msg="re-entry restarts from one fade step, not from the old weight")

    def test_Update_InvalidInput_Raises(self):
        with self.assertRaises(ValueError):
            ReflectionBudget(-1)
        with self.assertRaises(ValueError):
            ReflectionBudget(1).update([Source(1, math.nan, 0.0)], DT)
        with self.assertRaises(ValueError):
            ReflectionBudget(1).update([Source(1, 1, 0.0), Source(1, 2, 0.0)], DT)

    def test_Audibility_DistanceDoubling_Loses6dB(self):
        self.assertAlmostEqual(audibility_db(Source(1, 2, 0.0)) - audibility_db(Source(1, 4, 0.0)), 6.0206, 3)

    def test_Update_Settle_DelaysFadeInAfterRelease(self):
        budget = ReflectionBudget(1, settle_s=0.25)
        run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 100, 0.0)], 60)
        weights = {}
        incoming_started = None
        for tick in range(120):
            weights = budget.update([Source(1, 10, 0.0), Source(2, 2, 0.0)], DT)
            if incoming_started is None and weights[2] > 0:
                incoming_started = tick
                self.assertEqual(weights[1], 0.0)
        # hold 30 ticks + fade-out 15 + settle 15
        self.assertGreaterEqual(incoming_started, 59)
        self.assertEqual(weights[2], 1.0)


    def test_Select_Overlap_SwapsWithoutStarving(self):
        strict = handoff_frames(overlap=False)
        overlap = handoff_frames(overlap=True)
        self.assertEqual(strict["both"], 0, "strict mode never doubles the budget")
        self.assertGreater(strict["silence"], 15, "the incoming source waits out fade plus settle")
        self.assertEqual(overlap["silence"], 0, "overlap removes that handoff silence")
        self.assertLessEqual(overlap["both"], 15, "one fade of simultaneous ownership at most")

    def test_Update_OverlapEnabled_RandomSceneKeepsCeilings(self):
        # Spread-out frames so incumbents actually change hands before sources vanish.
        for overlap, ceiling in ((False, 1), (True, 2)):
            budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 1 + int(overlap))
            for tick in range(1000):
                sources = [Source(i, 4.0 + 12.0 * ((tick // 37 + i) % 7), 12.0 - 10.0 * ((tick // 61 + i) % 5))
                           for i in range(4)]
                weights = budget.update(sources, DT)
                self.assertLessEqual(sum(w > 0 for w in weights.values()), ceiling)
                self.assertEqual(set(weights), {s.id for s in sources})

    def test_Ceiling_ThreeMutations_AreEachObservable(self):
        """Forcing the option on, forcing it off, and inflating the ceiling must each be seen.

        WHY one probe of peak and silence: the strict/loose swap only moves the silence count
        and the ceiling bump only moves the peak, so checking both numbers rejects all three
        mutations instead of accepting whichever one happens to match.
        """
        strict = probe_peak_and_silence(1)
        loose = probe_peak_and_silence(2)
        self.assertEqual((strict["peak"], loose["peak"]), (1, 2), "ceiling bump changes the peak")
        self.assertGreater(strict["silence"], 0, "overlap forced on would zero the strict silence")
        self.assertEqual(loose["silence"], 0, "overlap forced off would reintroduce the silence")

    def test_Ceiling_OverBudget_IsUnreachable(self):
        """The peak reaches the constructed ceiling and never crosses it.

        WHY only ONE incumbent is released: two releases at K=2 already spend the whole
        K+1 ceiling, so that scenario cannot distinguish a correct ceiling from a cap.
        """
        for budget, ceiling in ((1, 1), (1, 2), (2, 2), (2, 3)):
            selector = ReflectionBudget(budget, 3.0, 0.5, 0.25, 0.3, ceiling)
            held = {index: 30.0 - 10.0 * index for index in range(budget)}
            held.update({index: -40.0 for index in range(budget, 8)})
            for _ in range(90):
                selector.update_scores(held, DT)
            replaced, newcomer = 0, budget
            peak = 0
            for tick in range(120):
                scores = dict(held)
                scores[replaced], scores[newcomer] = -40.0, 40.0
                weights = selector.update_scores(scores, DT)
                active = sum(w > 0 for w in weights.values())
                self.assertLessEqual(active, ceiling, f"budget {budget} ceiling {ceiling} exceeded")
                peak = max(peak, active)
            self.assertEqual(peak, ceiling, f"budget {budget} ceiling {ceiling} never reached its ceiling")

    def test_Select_ConstantImportanceLead_HoldsOwner(self):
        sources = [Source(1, 4.0, 0.0), Source(2, 6.0, 0.0)]
        weights = run(ReflectionBudget(1), lambda _: sources, 120)
        self.assertEqual(weights[1], 1.0, "a steady loud source keeps its reflection")

    def test_Update_SimultaneousReleases_SingleTransient(self):
        # Sources 1 and 2 overtake the incumbent on the same tick: exactly one of them may
        # open the transient, and a never-selected source can never take it either.
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 2)
        for _ in range(60):
            budget.update_scores({0: 12.0, 1: -20.0, 2: -20.0, 3: -40.0}, DT)
        opened = set()
        for tick in range(90):
            weights = budget.update_scores({0: -20.0, 1: 12.0, 2: 12.0, 3: -40.0}, DT)
            owners = {source_id for source_id, w in weights.items() if w > 0}
            if len(owners) > 1:
                opened |= owners - {0}
            self.assertLessEqual(len(owners), 2, "transient ceiling")
        self.assertEqual(opened, {1}, "a second opener waits for the first to finish")
        self.assertEqual(weights[1], 1.0)

    def test_Update_RemovedOwner_ReleasesItsTransientSlot(self):
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 2)
        run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 100, 0.0)], 60)
        weights = {}
        for tick in range(120):
            sources = [Source(2, 2, 0.0)] if tick < 2 else [Source(1, 10, 0.0), Source(2, 2, 0.0)]
            weights = budget.update(sources, DT)
        self.assertEqual(weights[2], 1.0, "a vanished incumbent must not block the challenger")

    def test_Realistic_SlowOrbit_KeepsFewImportantOwners(self):
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3)
        owners, idle = set(), 0
        for tick in range(20 * 60):
            weights = budget.update(realistic_sources(tick), DT)
            owners.update(i for i, w in weights.items() if w > 0)
            idle += not any(weights.values())
        # Importance keeps the rewarded sources in charge even when ring sources pass near.
        self.assertEqual(len(owners), 4)
        self.assertTrue(all(index % 8 in (1, 5) for index in owners))
        self.assertLess(idle / (20 * 60), 0.2)

    def test_Realistic_OrbitOverlap_RemovesGaps(self):
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 2)
        idle = 0
        for tick in range(20 * 60):
            weights = budget.update(realistic_sources(tick), DT)
            idle += not any(weights.values())
            self.assertLessEqual(sum(w > 0 for w in weights.values()), 2)
        self.assertEqual(idle, 0)

    def test_Realistic_Sources_AreSlowAndWeighted(self):
        samples = [realistic_sources(tick) for tick in (0, 900, 1800)]
        self.assertEqual({len(sample) for sample in samples}, {REALISTIC.sources})
        for sample in samples:
            importance = {source.id: source.importance for source in sample}
            self.assertEqual(sum(value == 1.0 for value in importance.values()), 4)
            self.assertTrue(all(source.distance_m >= 1.0 for source in sample))
            self.assertEqual(importance[0], REALISTIC.importance[0])
        # Pinned: the layout must come from the shared generator (seed and interleaved draws),
        # a broadcast or per-source seed would keep every aggregate check above passing.
        self.assertAlmostEqual(samples[1][0].distance_m, 10.63097494736492, places=9,
                               msg="source 0 must follow the drawn sweep of the reference layout")
        drift = max(abs(a.distance_m - b.distance_m) for a, b in zip(samples[0], samples[1]))
        self.assertLess(drift, 12.0, "slow movement: less than a ring crossing per 15 s")

    def test_Agitated_BudgetOne_LosesDaysOfReflection(self):
        # Reproduces the measured ~33% gap the overlap option exists to close.
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3)
        scenario = AgitatedScenario(sources=32)
        idle = sum(not any(budget.update(agitated_sources(tick, 60, scenario), DT).values())
                   for tick in range(20 * 60))
        self.assertGreater(idle / (20 * 60), 0.15)

    def test_Update_OverlapAgitated_RealLayout_NeverExceedsKPlusOne(self):
        # Pinned production vector: K=2 overlap on the 32-source agitated layout that
        # dynamic-v3 records; the ceiling guard is what keeps the peak at K+1 from tick 62.
        scenario = AgitatedScenario(sources=32)
        budget = ReflectionBudget(2, 3.0, 0.5, 0.25, 0.3, 3)
        peaks = [sum(w > 0 for w in budget.update(agitated_sources(tick, 60, scenario), DT).values())
                 for tick in range(1200)]
        self.assertEqual(max(peaks), 3, "overlap keeps the real agitated layout at K+1")

    def test_Agitated_Overlap_KeepsReflectionPresent(self):
        budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 2)
        scenario = AgitatedScenario(sources=32)
        idle, peak = 0, 0
        for tick in range(20 * 60):
            weights = budget.update(agitated_sources(tick, 60, scenario), DT)
            idle += not any(weights.values())
            peak = max(peak, sum(w > 0 for w in weights.values()))
        self.assertEqual(idle, 0)
        self.assertLessEqual(peak, 2)

    def test_Parity_Helper_ExportsReferenceVector(self):
        helper = subprocess.run([sys.executable, "-c", PARITY_SOURCE, "parity", "--ticks=50"],
                                capture_output=True, text=True, check=False)
        self.assertEqual(helper.returncode, 0, helper.stderr)
        vector = json.loads(helper.stdout)
        self.assertEqual([row["overlap"] for row in vector["runs"]], [False, True])
        for row in vector["runs"]:
            self.assertEqual(set(map(int, row["final"])) - set(range(12)), set(), "weights keyed by source id")
            self.assertLessEqual(row["counters"]["peak"], 3, "randomised vector stays within budget+1")

    def test_Parity_Helper_ExportsBothLayouts(self):
        helper = subprocess.run([sys.executable, "-c", PARITY_SOURCE, "layouts", "--ticks=31"],
                                capture_output=True, text=True, check=False)
        self.assertEqual(helper.returncode, 0, helper.stderr)
        frames = json.loads(helper.stdout)["frames"]
        self.assertEqual(set(frames), {"agitated", "realistic"})
        self.assertEqual({len(rows) for rows in frames.values()}, {31}, "one frame per tick")
        # Pinned source 0: a seed, draw order or count drift moves these and nothing else here.
        self.assertEqual(round(frames["realistic"][30][0][1], 6), SOURCE_MARKS[0], "realistic layout drifted")
        self.assertEqual(round(frames["agitated"][30][0][1], 6), SOURCE_MARKS[1], "agitated layout drifted")

    def test_Parity_Helper_ExportsRealisticFrames(self):
        helper = subprocess.run([sys.executable, "-c", PARITY_SOURCE, "realistic", "--ticks=3"],
                                capture_output=True, text=True, check=False)
        self.assertEqual(helper.returncode, 0, helper.stderr)
        payload = json.loads(helper.stdout)
        frames = payload["frames"]
        self.assertEqual(len(frames), 3, "one frame per tick")
        self.assertTrue(all(len(frame) == len(realistic_sources(0)) for frame in frames))
        self.assertTrue(all(isinstance(row[0], int) and math.isfinite(row[1]) for frame in frames for row in frame))
        for run in payload["runs"]:
            self.assertEqual(set(map(int, run["final"])), set(range(REALISTIC.sources)),
                             "weights keyed by every source of the realistic layout")
            self.assertLessEqual(run["counters"]["peak"], 2)


def handoff_frames(overlap):
    """Counts frames with no reflection at all and with two owners during one handoff."""
    budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, 1 + int(overlap))
    run(budget, lambda _: [Source(1, 10, 0.0), Source(2, 100, 0.0)], 60)
    silence, both = 0, 0
    for _ in range(120):
        weights = budget.update([Source(1, 10, 0.0), Source(2, 2, 0.0)], DT)
        silence += not any(weights.values())
        both += weights[1] > 0 and weights[2] > 0
    return {"silence": silence, "both": both}


def probe_peak_and_silence(ceiling):
    """Peak active weight and handoff silence frames for one constructed ceiling."""
    budget = ReflectionBudget(1, 3.0, 0.5, 0.25, 0.3, ceiling)
    for _ in range(60):
        budget.update_scores({0: 5.0, 1: -40.0}, DT)
    peak, silence = 0, 0
    for _ in range(60):
        weights = budget.update_scores({0: -40.0, 1: 5.0}, DT)
        active = sum(w > 0 for w in weights.values())
        peak = max(peak, active)
        silence += active == 0
    return {"peak": peak, "silence": silence}


if __name__ == "__main__":
    unittest.main()
