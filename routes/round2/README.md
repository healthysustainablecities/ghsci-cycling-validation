# Round 2 route files (archived)

These are the route files the Round 2 validators reviewed, extracted unchanged from this
repository's history at commit `e350094^` (the last commit before the Round 2C rebuild).
They were routed **undirected** (one-way streets could be ridden either way).

They serve two purposes:

- **Point locations for re-review.** `prepare-validation-materials.ps1` passes each file to
  `_export_validation_routes.py --points-from`, which snaps every Round 2 point to the
  nearest current sample point and routes it on the current (directed) network. The
  result is published as `routes/<slug>_routes_round2pts.json`, offered in the dashboard
  as "Same points as Round 2".
- **What changed.** The dashboard reads them to draw each point's Round 2 route beneath
  the current one and to compare distances.

A Round 2 response CSV is carried onto the Round 2 points only when its `generated`
column equals the `generated` stamp below.

| City | `generated` |
|---|---|
| barcelona | 2026-09-13T20:25:28+00:00 |
| chennai | 2026-09-13T20:16:27+00:00 |
| curitiba | 2026-09-14T08:04:39+00:00 |
| dar_es_salaam | 2026-09-13T21:45:45+00:00 |
| helsinki | 2026-10-09T01:08:28+00:00 (Round 2B regeneration; the earlier 2026-09-13 set is not archived) |
| melbourne | 2026-09-13T22:57:20+00:00 |
| mexico_city_proper | 2026-09-13T22:22:52+00:00 |
| minneapolis | 2026-09-14T08:32:22+00:00 |
| suzhou | 2026-09-14T08:18:36+00:00 |
| tarragona | 2026-09-14T07:56:10+00:00 |
| turin | 2026-09-13T19:45:54+00:00 |
| valencia | 2026-09-13T20:35:25+00:00 |
| wurzburg | 2026-09-14T05:44:38+00:00 |
