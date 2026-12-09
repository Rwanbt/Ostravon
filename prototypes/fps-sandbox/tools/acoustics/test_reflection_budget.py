import math
import random
import unittest

from reflection_budget import ReflectionBudget, Source, audibility_db

DT = 1 / 60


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
        self.assertEqual(budget.update([Source(1, 1, 0.0)], DT)[1], DT / 0.25, "re-entry fades in from 0")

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


if __name__ == "__main__":
    unittest.main()
