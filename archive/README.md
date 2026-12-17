# Rain archive (since 17 Dec 2026)

Kept to learn, after a few rain events, how much to trust each rain model and to build our own blend for the forecast map.

- `obs/YYYY-MM.txt`: IMS measured rain, one line per 10 minutes: `time id=mm ...` (Israel winter time; public IMS last-hour file; written every 30 min by the job "Sensor every 30 min", `tools/ims_rain_obs.sh`).
- `fc/YYYY-MM.csv`: what COSMO-IL, ECMWF-IL, ICON-IL (3-hour, IMS maps) and ICON-EU (1-hour) forecast at each station, one line per model, run and forecast time, values in the order of `fc/stations.csv` (job "Forecast every 6 h", `tools/fc_archive.py`). `fc/runs.txt` lists the runs stored.
