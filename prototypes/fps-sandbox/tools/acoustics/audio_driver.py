"""Sandbox wiring for the Godot audio driver used by native qualification runs.

Dummy mixes fixed 4096-frame blocks and sleeps after each one, so its clock drift
accumulates DSP time; a real driver is required to judge real-time behaviour.
"""
import os
from pathlib import Path

DRIVERS = ("Dummy", "PulseAudio")


def driver_options(driver: str) -> tuple[list[str], list[str]]:
    """Return (bwrap mounts/env, Godot flags replacing --headless) for the driver."""
    if driver == "Dummy":
        return [], ["--headless", "--audio-driver", "Dummy"]
    if driver != "PulseAudio":
        raise ValueError(f"Unsupported audio driver: {driver}")
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    socket = Path(runtime, "pulse", "native") if runtime else None
    if socket is None or not socket.is_socket():
        raise RuntimeError("PulseAudio socket not found under $XDG_RUNTIME_DIR/pulse/native")
    # WHY: --headless would force the Dummy driver; keep display/rendering headless only.
    return (["--ro-bind", str(socket), "/run/pulse/native", "--setenv", "PULSE_SERVER", "unix:/run/pulse/native"],
            ["--display-driver", "headless", "--rendering-driver", "dummy", "--audio-driver", "PulseAudio"])
