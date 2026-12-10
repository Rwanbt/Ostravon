import math
import unittest

from physical_reference import (energy_partition, reflection_from_effective_loss, speed_of_sound,
                                air_absorption_db_per_m, room_decay_s, load_registry)


class PhysicalReferenceTest(unittest.TestCase):
    def test_energy_conservation(self):
        report = energy_partition(0.1, 0.2, 0.4)
        self.assertAlmostEqual(sum(report[k] for k in ("absorbed_energy", "transmitted_energy", "specular_energy", "diffuse_energy")), 1.0)
        self.assertAlmostEqual(report["reflected_pressure_magnitude"] ** 2, 0.7)
        self.assertAlmostEqual(report["specular_pressure_magnitude"] ** 2, 0.42)

    def test_invalid_fractions(self):
        for values in ((0.8, 0.3, 0.1), (-0.1, 0.2, 0.3), (0.2, 0.2, math.nan)):
            with self.assertRaises(ValueError):
                energy_partition(*values)

    def test_effective_loss_is_not_pressure(self):
        self.assertAlmostEqual(reflection_from_effective_loss(0.02), math.sqrt(0.98))

    def test_air_reference(self):
        # At 20C, 50% RH, 1 atm, pure-tone loss at 1 kHz is about 4.66 dB/km.
        self.assertAlmostEqual(air_absorption_db_per_m(1000), 0.004664, places=5)
        self.assertGreater(air_absorption_db_per_m(8000), air_absorption_db_per_m(1000) * 10)
        with self.assertRaises(ValueError):
            air_absorption_db_per_m(1000, humidity_percent=0.5)

    def test_diffuse_room(self):
        hard = room_decay_s((10, 4, 10), 0.02, 1000)
        soft = room_decay_s((10, 4, 10), 0.6, 1000)
        self.assertGreater(hard["sabine_seconds"], soft["sabine_seconds"] * 10)
        self.assertLess(hard["eyring_seconds"], hard["sabine_seconds"])
        self.assertAlmostEqual(250 / speed_of_sound(20), 0.7284, places=3)

    def test_sourced_registry(self):
        data = load_registry()
        self.assertEqual(len(data["room_effective_loss"]), 10)
        self.assertEqual(len(data["steam_audio_presets"]), 8)
        self.assertEqual(data["room_effective_loss"]["concrete_smooth"]["effective_energy_loss"][3], 0.02)
