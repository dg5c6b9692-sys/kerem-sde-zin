# Kerem Sde Zin

Phone web app for the Kerem Sde Zin vineyard (Sde Boker, Negev Highlands). It shows a 3D farm map (vineyard blocks,
vines, orchard and irrigation), the soil sensor (air temperature, humidity, soil moisture and temperature at 30 cm,
pore-water EC) and cold units since 1 November. Each hour under 7.2 °C counts +1 and each hour above 18 °C counts −1,
netted per day.

- `docs/`: the site (GitHub Pages). Add it to an iPhone home screen from Safari: Share, then Add to Home Screen.
- `.github/workflows/update.yml`: every hour it downloads the sensor data and rebuilds `docs/data/sensor.json`.
  The sensor login is stored in the repository secrets `SENSOR_URL`, `SENSOR_USER` and `SENSOR_PASS`.
- `tools/sensor_build.sh`: CSV to JSON. It is a copy of `scripts/sensor_build.sh` in the farm folder.

Satellite imagery © Esri, Maxar, Earthstar Geographics.
