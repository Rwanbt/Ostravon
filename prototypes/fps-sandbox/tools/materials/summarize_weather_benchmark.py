#!/usr/bin/env python3
"""Summarize complete route benchmark reports without discarding repeat drift."""
import argparse
import hashlib
import json
import math
import statistics
from pathlib import Path


def percentile(values, q):
    ordered = sorted(v for v in values if math.isfinite(v) and v > 0)
    return ordered[max(0, math.ceil(len(ordered) * q) - 1)] if ordered else None


def summarize(path):
    raw = path.read_bytes()
    report = json.loads(raw)
    if report['failures'] or report['route_frames'] != 240:
        raise ValueError(f'Failed or incompatible benchmark: {path}')
    expected = {(r, t) for r in range(3) for t in range(3)}
    runs = report['runs']
    if len(runs) != 9 or {(r['round'], r['tier']) for r in runs} != expected:
        raise ValueError(f'Incomplete repeat matrix: {path}')
    result = {k: v for k, v in report.items() if k != 'runs'}
    result['raw_report_sha256'] = hashlib.sha256(raw).hexdigest()
    result['raw_report_bytes'] = len(raw)
    result['runs'] = [{k: v for k, v in r.items() if not k.startswith('raw_')} for r in runs]
    result['tiers'] = []
    n = report['route_frames']
    for tier in range(3):
        rows = sorted((r for r in runs if r['tier'] == tier), key=lambda r: r['round'])
        if any(len(r['raw_gpu_ms']) != n or len(r['raw_wall_ms']) != n or r['gpu']['samples'] != n or r['wall']['samples'] != n for r in rows):
            raise ValueError(f'Incomplete timing data: {path} tier {tier}')
        medians = [r['gpu']['p50_ms'] for r in rows]
        gpu = [v for r in rows for v in r['raw_gpu_ms']]
        wall = [v for r in rows for v in r['raw_wall_ms']]
        segments = []
        for i in range(4):
            part = [v for r in rows for v in r['raw_gpu_ms'][i*n//4:(i+1)*n//4]]
            segments.append({'segment': i, 'gpu_p50_ms': percentile(part, .5), 'gpu_p95_ms': percentile(part, .95), 'gpu_p99_ms': percentile(part, .99)})
        result['tiers'].append({'tier': tier, 'samples': len(gpu), 'gpu_p50_ms': percentile(gpu, .5), 'gpu_p95_ms': percentile(gpu, .95), 'gpu_p99_ms': percentile(gpu, .99), 'gpu_max_ms': max(gpu), 'repeat_median_ms': medians, 'median_of_repeat_medians_ms': statistics.median(medians), 'repeat_span_ms': max(medians)-min(medians), 'wall_p99_ms': percentile(wall, .99), 'wall_max_ms': max(wall), 'wall_over_33_33': sum(v > 1000/30 for v in wall), 'wall_over_50': sum(v > 50 for v in wall), 'simulation_cpu_p95_median_ms': statistics.median(r['simulation_cpu']['p95_ms'] for r in rows), 'segments': segments})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('reports', nargs='+', type=Path)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    results = [summarize(path) for path in args.reports]
    if len({r['renderer'] for r in results}) != len(results):
        parser.error('Each report must represent a distinct renderer')
    args.out.write_text(json.dumps({'schema': 1, 'backends': results}, indent=2, allow_nan=False)+'\n')
    for r in results:
        print(r['renderer'])
        for t in r['tiers']:
            print('  tier %d: GPU p50/p95/p99 %.3f/%.3f/%.3f ms; repeat span %.3f ms; >33.3ms wall %d' % (t['tier'], t['gpu_p50_ms'], t['gpu_p95_ms'], t['gpu_p99_ms'], t['repeat_span_ms'], t['wall_over_33_33']))


if __name__ == '__main__':
    main()
