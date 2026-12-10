#!/usr/bin/env python3
"""Offline physical checks; no game defaults, no adopted native backend parameters."""

import argparse
import json
import math
from pathlib import Path

REGISTRY = Path(__file__).with_name("materials") / "reference-materials.json"
REFERENCE_T_K = 293.15
REFERENCE_P_KPA = 101.325


def fraction(value):
    if not math.isfinite(value) or not 0 <= value <= 1:
        raise ValueError("Energy fraction must be in [0, 1]")
    return value


def energy_partition(absorption, transmission, scattering):
    """Independent energy fractions; do not use for effective room loss plus transmission."""
    absorption, transmission, scattering = map(fraction, (absorption, transmission, scattering))
    reflected = 1.0 - absorption - transmission
    if reflected < -1e-12:
        raise ValueError("Absorbed and transmitted energy exceed incident energy")
    reflected = max(0.0, reflected)
    specular = reflected * (1.0 - scattering)
    diffuse = reflected * scattering
    return {"absorbed_energy": absorption, "transmitted_energy": transmission,
            "specular_energy": specular, "diffuse_energy": diffuse,
            "reflected_pressure_magnitude": math.sqrt(reflected),
            "specular_pressure_magnitude": math.sqrt(specular),
            "diffuse_pressure_magnitude": math.sqrt(diffuse),
            "transmitted_pressure_magnitude": math.sqrt(transmission)}


def reflection_from_effective_loss(effective_loss):
    """Measured equivalent loss may already include leakage/transmission."""
    return math.sqrt(1.0 - fraction(effective_loss))


def speed_of_sound(temperature_c):
    if not math.isfinite(temperature_c) or not -20 <= temperature_c <= 50:
        raise ValueError("Temperature outside diagnostic model range")
    return 343.2 * math.sqrt((temperature_c + 273.15) / REFERENCE_T_K)


def air_absorption_db_per_m(frequency_hz, temperature_c=20.0, humidity_percent=50.0, pressure_kpa=101.325):
    """ISO 9613-1 pure-tone analytical formula in dB/m, within declared range.

    Humidity is a percentage (50, not 0.5); h is molar percentage. No ground,
    wind, refraction or inverse-distance term is included.
    """
    speed_of_sound(temperature_c)
    if (not all(math.isfinite(v) for v in (frequency_hz, humidity_percent, pressure_kpa))
            or not 50 <= frequency_hz <= 10000 or not 10 <= humidity_percent <= 100
            or not 80 <= pressure_kpa <= 110):
        raise ValueError("Outside supported pure-tone diagnostic range")
    temperature = temperature_c + 273.15
    ratio_t = temperature / REFERENCE_T_K
    ratio_p = pressure_kpa / REFERENCE_P_KPA
    vapour_pressure = REFERENCE_P_KPA * 10 ** (-6.8346 * (273.16 / temperature) ** 1.261 + 4.6151)
    humidity = humidity_percent * vapour_pressure / pressure_kpa
    oxygen = ratio_p * (24 + 40400 * humidity * (0.02 + humidity) / (0.391 + humidity))
    nitrogen = ratio_p / math.sqrt(ratio_t) * (9 + 280 * humidity * math.exp(-4.17 * (ratio_t ** (-1 / 3) - 1)))
    f2 = frequency_hz ** 2
    classical = 1.84e-11 / ratio_p * math.sqrt(ratio_t)
    vibrational = (0.01275 * math.exp(-2239.1 / temperature) * oxygen / (oxygen ** 2 + f2)
                   + 0.1068 * math.exp(-3352.0 / temperature) * nitrogen / (nitrogen ** 2 + f2))
    return 8.686 * f2 * (classical + ratio_t ** -2.5 * vibrational)


def room_decay_s(dimensions_m, equivalent_loss, frequency_hz, temperature_c=20.0, humidity_percent=50.0):
    """Sabine/Eyring ideal diffuse-field estimates with atmospheric loss.

    Assumes uniformly treated closed rectangular room; not an acoustic render.
    """
    x, y, z = dimensions_m
    if not all(math.isfinite(v) and v > 0 for v in dimensions_m):
        raise ValueError("Invalid dimensions")
    loss = fraction(equivalent_loss)
    volume, area = x * y * z, 2 * (x * y + x * z + y * z)
    coefficient = air_absorption_db_per_m(frequency_hz, temperature_c, humidity_percent)
    # Energy exponential coefficient from dB/m. The equivalent absorption area
    # of air is 4*m*V for a diffuse field (mean free path 4V/S).
    air_area = 4 * (math.log(10) / 10 * coefficient) * volume
    factor = 24 * math.log(10) / speed_of_sound(temperature_c)
    sabine = factor * volume / (area * loss + air_area)
    eyring = 0.0 if loss == 1 else factor * volume / (-area * math.log1p(-loss) + air_area)
    return {"sabine_seconds": sabine, "eyring_seconds": eyring, "air_loss_db_per_m": coefficient}


def load_registry():
    data = json.loads(REGISTRY.read_text(encoding="utf-8"))
    if data["schema_version"] != 1 or data["status"] != "candidate_calibration_reference_not_runtime":
        raise ValueError("Unexpected material registry version or status")
    for row in data["room_effective_loss"].values():
        if len(row["effective_energy_loss"]) != len(data["octave_band_hz"]):
            raise ValueError("Band count mismatch")
        if row["transmission_energy"] is not None or row["scattering_fraction"] is not None:
            raise ValueError("Do not infer missing physical properties")
        for loss in row["effective_energy_loss"]:
            fraction(loss)
    for row in data["steam_audio_presets"].values():
        if len(row["absorption_energy"]) != len(data["steam_audio_band_hz"]) or len(row["transmission_energy"]) != len(data["steam_audio_band_hz"]):
            raise ValueError("SDK band count mismatch")
        for absorption, transmission in zip(row["absorption_energy"], row["transmission_energy"], strict=True):
            energy_partition(absorption, transmission, row["scattering_fraction"])
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--temperature", type=float, default=20.0)
    parser.add_argument("--humidity", type=float, default=50.0)
    args = parser.parse_args()
    registry = load_registry()
    loss = registry["room_effective_loss"]["concrete_smooth"]["effective_energy_loss"]
    bands = {}
    for frequency, coefficient in zip(registry["octave_band_hz"], loss, strict=True):
        bands[str(frequency)] = {**room_decay_s((10, 4, 10), coefficient, frequency, args.temperature, args.humidity),
                                 "effective_energy_loss": coefficient, "pressure_reflection": reflection_from_effective_loss(coefficient)}
    print(json.dumps({"status": "theoretical_not_measured", "room_m": [10, 4, 10],
                      "temperature_c": args.temperature, "humidity_percent": args.humidity,
                      "flight_time_250m_s": 250 / speed_of_sound(args.temperature), "bands": bands}, indent=2))


if __name__ == "__main__":
    main()
