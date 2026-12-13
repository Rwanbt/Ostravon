#!/usr/bin/env python3
"""Run the weather lab qualification on an already imported review runtime."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

RENDERERS = ('forward_plus', 'mobile', 'gl_compatibility')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--runtime', type=Path, required=True)
    p.add_argument('--godot', default='godot')
    p.add_argument('--renderer', choices=RENDERERS, default='forward_plus')
    p.add_argument('--name', required=True, help='Unique report name, without spaces')
    p.add_argument('--frames', type=int, default=3600)
    p.add_argument('--target', type=int, choices=(30, 60, 90, 120), default=60)
    p.add_argument('--resolution', default='1280x720')
    p.add_argument('--display-driver', help='Optional explicit display backend')
    p.add_argument('--timeout', type=int, default=600)
    p.add_argument('--focused', action='store_true', help='Use the real production feedback callback with focus gating')
    args = p.parse_args()
    runtime = args.runtime.resolve()
    if not (runtime / 'project.godot').is_file() or not (runtime / 'runtime_manifest.json').is_file():
        p.error('An imported local review runtime is required; this is not a production export.')
    if not (runtime / 'tests/shader_weather_endurance_probe.gd').is_file():
        p.error('Synchronize the benchmark scripts into the runtime first.')
    if not re.fullmatch(r'[A-Za-z0-9_-]+', args.name):
        p.error('Invalid report name')
    if not 1200 <= args.frames <= 21600 or args.frames % 240:
        p.error('Frames must be a multiple of 240 between 1200 and 21600')
    if not re.fullmatch(r'[1-9]\d{2,3}x[1-9]\d{2,3}', args.resolution) or args.timeout <= 0:
        p.error('Invalid resolution or timeout')
    width, height = map(int, args.resolution.split('x'))
    if not (320 <= width <= 7680 and 240 <= height <= 4320):
        p.error('Resolution must be within 320x240 to 7680x4320')
    relative = '.godot/weather-endurance-' + args.name
    out = runtime / relative
    if out.exists():
        p.error(f'Report directory already exists: {out}')
    cmd = [args.godot, '--path', str(runtime), '--windowed', '--resolution', args.resolution,
           '--rendering-method', args.renderer, '--script', 'res://tests/shader_weather_endurance_probe.gd']
    if args.display_driver:
        cmd += ['--display-driver', args.display_driver]
    cmd += ['--', 'res://' + relative, args.renderer, str(args.frames), str(args.target), args.resolution]
    if args.focused:
        cmd.append('focused')
    try:
        completed = subprocess.run(cmd, check=False, timeout=args.timeout)
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f'Run interrupted: {exc}; inspect {out / "partial.json"}', file=sys.stderr)
        return 1
    report_path = out / 'report.json'
    if completed.returncode or not report_path.is_file():
        print(f'Incomplete run; inspect {out / "partial.json"}', file=sys.stderr)
        return 1
    report = json.loads(report_path.read_text(encoding='utf-8'))
    laps = [r for r in report['checkpoints'] if 'lap' in r]
    gpu_samples = sum(r['gpu']['samples'] for r in laps)
    wall_samples = sum(r['wall']['samples'] for r in laps)
    if not report['complete'] or report['failures'] or wall_samples != args.frames or report['hardware']['renderer'] != args.renderer:
        print(f'Unqualified run: {report_path}', file=sys.stderr)
        return 1
    print(f'Report: {report_path}\nGPU samples: {gpu_samples}/{args.frames}; wall samples: {wall_samples}/{args.frames}')
    if not report['hardware'].get('requested_resolution_met', False):
        print('Actual resolution below requested minimum; retain report as functional evidence only.', file=sys.stderr)
        return 2
    if args.focused and not report['hardware'].get('production_valid_window_observed', False):
        print('No valid focused production window observed; focus qualification unavailable.', file=sys.stderr)
        return 2
    if gpu_samples != args.frames:
        print('GPU timing incomplete; adaptive qualification unavailable.', file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
