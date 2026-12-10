"""A3.13/A3.14 contract checks without changing the existing Godot playback."""

import math
import unittest

from event_reference import (LOCAL_FEEDBACK, REMOTE_WORLD, make_event,
                             reference_arrival, reference_cardioid_pressure,
                             reference_head_angles)


class AcousticEventReferenceTest(unittest.TestCase):
    def event(self, locality=REMOTE_WORLD, position=(0, 1.4, -10), forward=(0, 0, 1)):
        return make_event("shot-42", "player-2", "Gunshots", locality,
                          position, forward, "pistol_shot", 120)

    def test_remote_physical_flight_time_is_diagnostic_not_network_schedule(self):
        event = self.event()
        result = reference_arrival(event, (0, 1.4, 0))
        self.assertAlmostEqual(result["theoretical_flight_time_s"], 10 / 343.2, places=8)
        self.assertIsNone(result["additional_playback_delay_s"])
        self.assertFalse(result["remote_clock_synchronized"])

    def test_local_feedback_never_gains_artificial_delay(self):
        event = self.event(locality=LOCAL_FEEDBACK)
        result = reference_arrival(event, (0, 1.4, 0), path_length_m=14)
        self.assertGreater(result["theoretical_flight_time_s"], 0)
        self.assertEqual(result["additional_playback_delay_s"], 0)

    def test_path_cannot_be_shorter_than_direct_distance(self):
        with self.assertRaisesRegex(ValueError, "shorter"):
            reference_arrival(self.event(), (0, 1.4, 0), path_length_m=9)
        with self.assertRaises(ValueError):
            reference_arrival(self.event(), (0, 1.4, 0), path_length_m=math.nan)

    def test_emitter_direction_and_head_reference(self):
        event = self.event(position=(0, 0, 0), forward=(0, 0, 1))
        self.assertEqual(reference_cardioid_pressure(event, (0, 0, 10)), 1.0)
        self.assertEqual(reference_cardioid_pressure(event, (0, 0, -10)), 0.0)
        self.assertAlmostEqual(reference_cardioid_pressure(event, (10, 0, 0)), 0.5)
        head = reference_arrival(event, (0, 1.4, 0))
        camera_offset = reference_arrival(event, (0, 2.0, 0))
        self.assertNotEqual(head["theoretical_flight_time_s"], camera_offset["theoretical_flight_time_s"])

    def test_head_space_directions_do_not_depend_on_camera(self):
        head, front, up = (0, 1.4, 0), (0, 0, -1), (0, 1, 0)
        for source, azimuth, elevation in (
            ((0, 1.4, -10), 0, 0), ((10, 1.4, 0), math.pi / 2, 0),
            ((0, 1.4, 10), math.pi, 0), ((0, 11.4, 0), None, math.pi / 2)):
            result = reference_head_angles(source, head, front, up)
            self.assertTrue(result["valid"])
            if azimuth is None:
                self.assertFalse(result["azimuth_valid"])
                self.assertIsNone(result["azimuth_rad"])
            else:
                self.assertTrue(result["azimuth_valid"])
                self.assertAlmostEqual(result["azimuth_rad"], azimuth, places=7)
            self.assertAlmostEqual(result["elevation_rad"], elevation, places=7)
        self.assertFalse(reference_head_angles(head, head, front, up)["valid"])
        with self.assertRaises(ValueError):
            reference_head_angles((0, 1, -10), head, front, (0, 0, -1))

    def test_rejects_bad_identity_orientation_and_type(self):
        with self.assertRaises(ValueError):
            make_event("shot", "player", "UnknownBus", REMOTE_WORLD, (0, 0, 0), (0, 0, 1), "shot", 1)
        with self.assertRaises(ValueError):
            self.event(position=(math.nan, 0, 0))
        with self.assertRaises(ValueError):
            self.event(forward=(0, 0, 0))
        with self.assertRaises(ValueError):
            make_event("shot", "player", "Gunshots", REMOTE_WORLD, (0, 0, 0), (0, 0, 1), "shot", True)
        with self.assertRaises(ValueError):
            self.event(locality="unknown")


if __name__ == "__main__":
    unittest.main()
