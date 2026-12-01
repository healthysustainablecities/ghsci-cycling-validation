# GHSCI Cycling Indicators validation
## Round 2, July 2026

This repository contains code for a dashboard presentation of preliminary results of cycling indicators developed for the [Global Healthy and Sustainable City Indicators (GHSCI)](https://github.com/healthysustainablecities/global-indicators) software.

## Round 2B (October 2026)

Isolated updates to how destinations are represented, made after the 26 September 2026 Round 2 baseline. These chiefly affected Helsinki, which was re-run on 8 October 2026; validators rated the 9 October data:

- **Public transport.** HSL's extended GTFS route types (701/702/704 bus, 109 commuter rail, 900 Jokeri light rail) are now mapped to transport modes. Before this, only 346 of the feed's 4,732 stops were analysed, and bus and commuter rail stops were left out of frequent public transport.
- **Fresh food.** Helsinki's strict fresh food definition now also counts convenience stores (e.g. K-Market, Alepa). The standard definition is kept as a sensitivity variant so results can still be compared with other cities.

No snapshot of the Round 2B state was kept. Its results were superseded by Round 2C.

## Round 2C (November 2026)

All 13 cities were re-run from scratch on 20–21 November 2026 with **directed routing**. A one-way street is now ridden only with the flow. Against the flow, the bike is walked, counted at three times the link's length (`contraflow: dismount`). Before this, routes could ride against one-way streets, which overstated access, most of all in cities with many of them. Street networks are now built from a dated OpenStreetMap extract (.pbf) rather than the Overpass API.

Changes to the dashboard:

- **Directed traffic arrows on the map.** *Show directed traffic arrows*, beneath the LTS network option, marks each one-way street with arrows at street zoom. It is off by default and is available only while the LTS network is shown.
- **Routes regenerated** for every city on the directed network. In the Validation activity each route shows its direction of travel and says whether it keeps to the flow of one-way streets.
- **Same points as Round 2.** The rebuilt network regenerated the sample points, so the same seed drew new points for Round 2C. The Start screen of the Validation activity now offers both: *New sample (Round 2C)*, and *Same points as Round 2*, which has the points reviewed in Round 2, re-routed on the directed network. Each Round 2 point moved under 1 m, onto the nearest current sample point.
  - **Bringing Round 2 answers back.** Load your Round 2 CSV with *Load saved responses*. Your point answers return on the Round 2 points, and Parts B and C come back too. Each Part A and Part B answer is pre-selected but must be confirmed (or changed) before it counts, because every route has been recalculated. A Round 2 record still in the same browser can be brought in with one button.
  - **What changed.** Under each destination, a line says whether the route is unchanged since Round 2, or gives the Round 2 and current distances. The Round 2 route is drawn as a thin, solid violet line beside the current route. It can be switched off with *Round 2 route* in the route key.
  - **Files.** `routes/round2/` holds the Round 2 route files, and `routes/<slug>_routes_round2pts.json` the re-routed points. Make the second with `prepare-validation-materials.ps1 <City> -Round2PointsOnly`. This leaves the published new-sample file alone, so progress files saved against it still load.
  - **CSV.** Four columns are appended: `point_set` (`new` or `round2`), `snap_m`, `r2_response` (the Round 2 answer carried onto that point) and `confirmed`. A `confirmed` of 0 appears only in a *Save progress* file.
- **Helsinki** also carries the Round 2B destination fixes described above. Its change since Round 2 therefore mixes the effect of directed routing with those fixes.

Files, folders and scripts for this round keep the name `round3` (for example `_snapshot_round3_2026-11-20/`, `_rerun_logs/round3/` and `ROUND3.md`).