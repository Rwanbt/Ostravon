# Projectile gameplay reference review

Status: provisional design inputs, not measured weapon specifications.

- NIST standard gravity: https://physics.nist.gov/cgi-bin/cuu/Value?gn= (9.80665 m/s², rounded to 9.81).
- Apex Legends community wiki: P2020 and R-99 pages report game projectile speed in Hammer units per second and metric conversions. https://apexlegends.wiki.gg/wiki/P2020 ; https://apexlegends.wiki.gg/wiki/R-99
- ARC Tracker community dataset: https://arctracker.io/items/arpeggio_i ; https://arctracker.io/items/rattler_i ; https://arctracker.io/items/kettle_iv . Values vary by weapon/version.
- Private REA-Game research: Apex weapon-fire/projectiles report documents distinct attack and hit events and projectile factory; Titanfall 2 weapon/damage report documents data-driven fields; Delta Force ballistics report documents damage-source/receiver identity. None recovers authoritative per-weapon ballistic tables. ARC Raiders report explicitly lacks balance numbers.

Decision: use fictional gameplay profiles of 400 and 480 m/s as provisional normal-speed defaults, with common gravity and editable debug speed. Keep existing damage curve, range caps and multiplayer hitscan unchanged. These are not measurements of the depicted firearm, and linear damping is a game approximation rather than a physical drag calibration. Validate feel through the existing lab; do not make slower debug speed the normal mode.
