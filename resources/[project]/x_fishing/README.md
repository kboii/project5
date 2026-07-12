x_fishing
===========
Advanced Fishing System resource (skeleton)

Overview
- Resource name: x_fishing
- Framework: QBCore (Config.Framework = 'QBCore')
- UI: uses x_ui resource for all NUI rendering (x_ui must implement an export or event listener to open 'fishing_minigame')

Installation
1. Place the x_fishing folder inside your resources directory: resources/[project]/x_fishing
2. Ensure x_core and x_ui are present in resources and started before x_fishing in server.cfg
   Example in server.cfg:
     start x_core
     start x_ui
     start x_fishing

Notes for developers
- The initial implementation is a skeleton:
  - config/*.lua contains sample fish and gear definitions
  - server/main.lua handles the minigame result endpoint (x_fishing:minigameResult)
  - client/main.lua provides a test command `/xfish_cast` which asks the server to open the minigame for a sample fish
- x_ui Integration expectations:
  - x_fishing expects x_ui to expose either an export named `Open`/`open` (exports['x_ui']:Open('fishing_minigame', data)) or handle an event `x_ui:open`.
  - If x_ui API differs, adapt client/main.lua to call the correct export/event, or update x_ui to add the expected export.

Next steps (to fully implement):
- Implement full casting flow (zones, bait consumption, animations)
- Implement NUI minigame inside x_ui (UI + logic). The minigame should call server event `x_fishing:minigameResult` with result payload on completion.
- Implement full fish spawn system and region config
- Implement durability, gear upgrades, boats, sonar, deliveries, achievements, daily tasks
- Add database persistence (mysql/oxmysql) for player progress

If x_ui or x_core are missing needed exports, they can be extended. Please tell me whether to proceed with implementing the NUI inside x_ui (I can modify x_ui as requested) or to build the minigame UI in a separate internal NUI.
