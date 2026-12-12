# P1 — explicit part field and targeted frontal implantation

Baseline ef052ed (PR #80 merged into dev). Both options default to zero and are opt-in. No gameplay or profile-schema change.

## Direction field
In Départ > Anatomique, "Position de la raie" (-100 to 100%, signed normalized scalp X) and "Raie et retombée" (0–100%) affect only the next explicit, confirmed generation. Supported profiles 0..4 (straight through 3A); tight curls retain the old field. AnatomicalGroom.generate options part_position [-1,1], part_strength [0,1]. Strength zero retains exact previous geometry. Continuous signed smoothstep divergence across a soft part, backward flow at its center, upper-scalp and nape fades, tangent projection and gravity blend. Independent of hairline_flow. Same first edge, knot count and arc lengths. The existing AnatomicalClearance.correct still runs before committing authored guides; generated curves are saved with the existing schema, not the transient settings. This is a geometric field, not a physical collision solver or authored scalp density part mask.

## Implantation
In Rendu > Racines individuelles, "Densité frontale 7–18 mm" (0/50/100%) changes the preview sampling, not authored guides. Separate from historical broad front_volume, whose preference for >=18mm reduced the target band. Hairline.front_band_weight has 3–7 and 18–28mm smooth fades, anterior azimuth and crown fades. Peak relative acceptance 2.25x, bounded probabilities; count remains fixed. Undo global rejection normalization for spacing estimation; previous floor is not reduced. Exact legacy result at zero. New optional final front_band_bias on sampler/build/backend, source key suffix only when nonzero, separate sample cache identity, preserved historical avatar disk/worker key. Nonzero targeted preview does not use avatar disk source cache. No change to nominal radius or visual scale; actual individual taper widths/lengths may differ because population and bindings change. Reallocation can change preview root IDs/parents; does not change author document. The option is not a persistent player profile setting.

Actual neutral scalp, bias1/front_volume0, count fixed:
| count | target bias | frontal 0–3mm | 3–7mm | 7–18mm | >=18mm | temporal | posterior | crown |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
|18432|0|128|416|1409|2932|4660|8887|1872|
|18432|0.5|127|456|1531|2970|4617|8731|1840|
|18432|1|127|451|1564|2946|4566|8778|1820|
|49152|0|329|1158|3820|7808|12340|23697|5032|
|49152|0.5|336|1166|4088|7960|12225|23377|4961|
|49152|1|343|1156|4091|7966|12079|23517|4965|

Counts by signed mask margin, not geodesic distance; frontal azimuth <65°, crown overlapping y>=1.65. 18k +11%, 49k +7.1% target roots, crown -2.8%/-1.3%. Mean nearest distance in target band slightly increases 1.003→1.023mm and .612→.633mm; this is allocation, NOT tighter spacing. Prefix exact from 18k to 49k for each option. Historical broad front_volume1 gave only 1297/3489 target roots. Higher sampling CPU cost; no performance gain claim.

## Actual Forward+ comparison
RTX3060, 18432 fibres, nominal 40µm radius, 192 guides, same camera/material/backing, MSAA4 and spatial 200%, logical viewport 798×571. Baseline hairline_flow .5, sweep .55, lift 10mm, bias/taper1, broad volume0, same material and light. Short straight 45mm, long 2B 280mm. Side part -.30 strength .80, target band1. 3A 120mm part -.20 strength .60 and target band1. Geometry-majority signal within fixed bare scalp masks, not measured physical opacity. Whole scalp and dense 7–18mm masks are different regions.

| condition | front dense | front whole | side dense | side whole | back whole | top whole |
|---|---:|---:|---:|---:|---:|---:|
| short baseline |25.59|43.23|15.83|56.95|62.31|51.84|
| short band only |31.07|46.65|19.01|57.44|61.76|50.39|
| short part+band |56.95|51.68|49.33|60.47|60.87|42.08|
| long baseline |17.73|38.37|13.48|83.87|99.51|87.46|
| long part only |48.34|46.51|80.55|95.15|91.58|59.88|
| long part+band |54.76|49.62|83.66|94.70|91.23|59.19|
| 3A part+band |46.94|53.49|74.63|89.20|88.07|63.77|

Percentages. 3A historical baseline in prior P1 matrix 25.40 dense frontal, not recaptured in this batch. [Short A/B](groom-review/p1-short-part-band-ab.jpg), [Long A/B](groom-review/p1-long-part-band-ab.jpg). Wider portraits include tips. The part is more legible and side coverage better, but top coverage loses 9.76 points short/28.27 long; back long loses 8.28 points. Hairline still hard/regular, long strands still thin and stylized, actual curls/draping and collision below scalp not qualified. Do not select as production default. Target band alone has modest coverage improvement with smaller crown tradeoff on short. Next use a regionally attenuated part field with independently controlled crown fill, improve hairline irregularity and evaluate multi-view coverage/actual shape jointly. No claim of realistic library completion.

## Qualification
Nine final CPU suites 26785 assertions: part field 8213, redistribution 7 scenario-level checks, part+band Studio 20, front volume 176, hairline flow 18276, hairline Studio 24, source cache 23, prepared store 19, async source 27. All zero failures. Seven actual Forward+ probes 34 assertions each = 238, total 27023. Import clean; workers tested neutral and morph head_width .6/head_height -.45, 28cm profiles 0 and 4 over subsets of 48 guides, zero observed free crossings and reliable inward >2mm on sampled long guides; unknown/outside support not a collision guarantee. Real Studio checks explicit generation, save/load, old exact return, fixed count/radius, token invalidation, warm source reuse, invalid input. CPU tests and GPU runs overlapped; cold timings observational only. No export or new merge. Logs/PNG in build/human/p1-part-band-1797101681.

Reproduce GPU with OSTRAVON_HUMAN_CAPTURE_DIR=<abs-dir> godot --path . --rendering-method forward_plus --script tests/human_groom_gpu_ribbon_studio_probe.gd -- --profile=2 --length=.28 --part=-.30 --part-strength=.80 --front-band=1 --p1-review --part-study. Set part strength and band to zero for baseline. CPU tests registered in scenarios; redistribution probe --legacy-sweep retains the original option sweep.
