"""Offline A3.13/A3.14 event and head-listener reference, not a game scheduler."""

import math

from physical_reference import speed_of_sound

# These buses are the ones currently owned by LabSpatialAudio.PROFILES.
SPATIAL_BUSES = frozenset(("Gunshots", "Footsteps", "BodyHits", "TargetHits",
                          "WorldImpacts", "Reloads", "Handling", "Melee"))
LOCAL_FEEDBACK = "local_feedback"
REMOTE_WORLD = "remote_world"


def point3(value, label):
    if (not isinstance(value, (tuple, list)) or len(value) != 3
            or not all(type(v) in (float, int) and math.isfinite(v) for v in value)):
        raise ValueError(f"Invalid 3D {label}")
    return tuple(float(v) for v in value)


def unit_direction(value, label):
    vector = point3(value, label)
    length = math.sqrt(sum(v * v for v in vector))
    if length <= 1e-9:
        raise ValueError(f"Zero-length {label}")
    return tuple(v / length for v in vector)


def make_event(event_id, source_id, bus, locality, source_position, source_forward,
               stream_key, physical_tick):
    """Versioned comparison payload; never changes authoritative shot results."""
    if (not isinstance(event_id, str) or not event_id
            or not isinstance(source_id, str) or not source_id
            or not isinstance(stream_key, str) or not stream_key
            or not isinstance(bus, str) or bus not in SPATIAL_BUSES
            or not isinstance(locality, str) or locality not in (LOCAL_FEEDBACK, REMOTE_WORLD)
            or type(physical_tick) is not int or physical_tick < 0):
        raise ValueError("Invalid acoustic event identity, category or tick")
    return {"schema_version": 1, "event_id": event_id, "source_id": source_id,
            "bus": bus, "locality": locality, "stream_key": stream_key,
            "source_position_m": point3(source_position, "source position"),
            "source_forward": unit_direction(source_forward, "source forward"),
            "physical_tick": physical_tick}


def reference_arrival(event, listener_head_position, temperature_c=20.0, path_length_m=None):
    """Physical flight-time diagnostic, not applied as additional playback latency.

    No clock synchronization is implied, and no UI/local sound is delayed.
    The path-length override is for a measured propagation path, not a guess.
    """
    head = point3(listener_head_position, "head listener position")
    source = point3(event["source_position_m"], "source position")
    distance = math.dist(head, source)
    velocity = speed_of_sound(temperature_c)
    if path_length_m is not None:
        if (type(path_length_m) not in (int, float) or not math.isfinite(path_length_m)
                or path_length_m < distance - 1e-8):
            raise ValueError("Physical propagation path cannot be shorter than direct distance")
    path = distance if path_length_m is None else float(path_length_m)
    is_local = event["locality"] == LOCAL_FEEDBACK
    if not is_local and event["locality"] != REMOTE_WORLD:
        raise ValueError("Unknown acoustic locality")
    return {"head_distance_m": distance, "physical_path_m": path,
            "theoretical_flight_time_s": path / velocity,
            "additional_playback_delay_s": 0.0 if is_local else None,
            "status": "theoretical_not_scheduled",
            "remote_clock_synchronized": False}


def reference_cardioid_pressure(event, listener_head_position):
    """Example directional pressure pattern, not a calibrated weapon profile."""
    source = point3(event["source_position_m"], "source position")
    head = point3(listener_head_position, "head listener position")
    direction = tuple(h - s for h, s in zip(head, source, strict=True))
    if sum(value * value for value in direction) <= 1e-18:
        return 1.0
    unit = unit_direction(direction, "listener direction")
    forward = unit_direction(event["source_forward"], "source forward")
    return (1.0 + sum(a * b for a, b in zip(forward, unit, strict=True))) / 2.0


def reference_head_angles(source_position, head_position, head_forward, head_up):
    """Signed head-relative angles, without choosing an HRTF or a game camera."""
    source = point3(source_position, "source position")
    head = point3(head_position, "head position")
    forward = unit_direction(head_forward, "head forward")
    up = unit_direction(head_up, "head up")
    if abs(sum(a * b for a, b in zip(forward, up, strict=True))) > 1e-4:
        raise ValueError("Head forward and up must be perpendicular")
    direction = tuple(s - h for s, h in zip(source, head, strict=True))
    distance = math.sqrt(sum(v * v for v in direction))
    if distance <= 1e-9:
        return {"valid": False, "reason": "source_coincident_with_head"}
    unit = tuple(v / distance for v in direction)
    right = (forward[1] * up[2] - forward[2] * up[1],
             forward[2] * up[0] - forward[0] * up[2],
             forward[0] * up[1] - forward[1] * up[0])
    to_right = sum(a * b for a, b in zip(unit, right, strict=True))
    to_forward = sum(a * b for a, b in zip(unit, forward, strict=True))
    to_up = sum(a * b for a, b in zip(unit, up, strict=True))
    horizontal = math.hypot(to_right, to_forward)
    return {"valid": True, "azimuth_valid": horizontal > 1e-9,
            "azimuth_rad": math.atan2(to_right, to_forward) if horizontal > 1e-9 else None,
            "elevation_rad": math.asin(max(-1.0, min(1.0, to_up))),
            "distance_m": distance, "reference": "head_not_camera"}
