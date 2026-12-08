# Spacing & Layout

There is **no spacing token file**; spacing is literal per component. Copy the
values of the equivalent existing screen.

Observed (Focus branch sub-screens, e.g. `goals_screen.dart`):
- Sub-header padding `fromLTRB(8, 8, 16, 6)`; back button 38×38, then 2 px gap.
- Scroll body padding `fromLTRB(12, 4, 12, 100)` (100 clears the floating nav).
- Card gap 12; inner banner padding `h12 v9`.
- `GlassCard` default padding `h12 v10`.
- `StatCard` padding `fromLTRB(6, 10, 6, 8)`.

Radii (`lib/theme/kaal_shape.dart`): card 12 · statCard 14 · altCard 10 ·
bottomNav 16 · roundChip 18 · sgrpIcon 8 · setIco/filterChip 6 · tag 5 ·
input 4 · pill 3 · switchTrack 9.

Motion (`lib/theme/kaal_motion.dart`): press 120 ms, scale 0.97; default
200 ms ease; screen slide-in 220 ms; long press 480 ms; spring
`Cubic(0.34, 1.56, 0.64, 1)`.

Elevation: none, except `StatCard`'s existing soft shadow. Depth = translucency.
