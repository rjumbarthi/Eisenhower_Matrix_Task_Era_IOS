# Components Inventory — `lib/widgets/`

| Need | Reuse | Notes |
|---|---|---|
| Glass surface | `GlassCard`, `Frosted` | surf + 0.5 bdr, radius 12, blur if setting on |
| Back button | `AddBackButton` | 38×38 chevron, ink2 |
| Tab top bar | `KaalTopBar` | title/subtitle/actions, `isSubScreen`, `leading` |
| Bottom nav | `KaalBottomNav` (via `AppShell`) | do not modify |
| Stat tile | `StatCard` | number + uppercase label |
| Progress | `KaalProgressBar` (3 px), `ProgressRing` | track = `surf3` |
| Badge | `KaalPill` | 9 px w600, tinted bg |
| Chips / segments | `KaalFilterChip`, `SegmentedControl`, `SizeChips` | |
| Toggle | `KaalToggle` | never Material `Switch` |
| Press feedback | `KaalPressable` | scale 0.97 |
| Rows | `TaskRow`, `HabitRow`, `NoteRow`, `TimelineRow`, `TaskMetaRow` | |
| Sheet / menu | `KaalSheet`, `KaalLongPressMenu`, `ContextMenu` | |
| Reward | `RewardModal`, `CompletedPanel` | |
| Charts | `BarChart`, `DonutChart`, `TrendLine`, `Heatmap`, `HabitBars` | |
| Split layout | `DualPaneLayout`, `DualPaneEmpty` | ≥600 px on mobile |
| Swipe tabs | `SwipeNav` | |

Private-to-screen (extract before reuse; needs approval):
`_SubHeader` (goals_screen), `_ProgressCard`, `_UtilCard`, `_DtnEmpty`
(focus_screen).

Missing: shared EmptyState / LoadingState / ErrorState.
