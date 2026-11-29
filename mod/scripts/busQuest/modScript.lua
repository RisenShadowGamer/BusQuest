-- Loads the BusQuest extensions and keeps them loaded across levels.
-- The unload mode is set before loading (as BeamNG's log asks) and again after,
-- both protected so a change in BeamNG's API can't stop the mod from loading.
-- v1.2.0: the mod got its final name, BusQuest. Saves of older versions move to
-- settings/busQuest/: each file is copied once, only if the new one does not exist yet. The old
-- folder is left untouched (backup). Protected, so a problem here can never stop the mod from loading.
pcall(function()
  local files = { 'settings.json', 'stats.json', 'achievements.json', 'busControls.json', 'distance.json',
    'passengers.json', 'savedTrip.json' }
  for _, f in ipairs(files) do
    local old, new = '/settings/bodoBusTours/' .. f, '/settings/busQuest/' .. f
    if FS:fileExists(old) and not FS:fileExists(new) then
      local data = jsonReadFile(old)
      if type(data) == 'table' then jsonWriteFile(new, data, true) end
    end
  end
end)

local exts = { 'busQuest_tripState', 'busQuest_distance', 'busQuest_cityRoutes',
  'busQuest_tourRoutes', 'busQuest_challengeRoutes', 'busQuest_busControls', 'busQuest_passengers', 'busQuest_savedTrip', 'busQuest_tripScore', 'busQuest_scenicTours', 'busQuest_achievements', 'busQuest_location', 'busQuest_startLocations', 'busQuest_localRoutes', 'busQuest_mapAdapter', 'busQuest_regionalRoutes', 'busQuest_helper', 'busQuest_sightseeing', 'busQuest_driverSkill', 'busQuest_tourBuses', 'busQuest_career', 'busQuest_seats', 'busQuest_wayline', 'busQuest_tickets', 'busQuest' }
for _, name in ipairs(exts) do pcall(setExtensionUnloadMode, name, 'manual') end
for _, name in ipairs(exts) do extensions.load(name) end
for _, name in ipairs(exts) do pcall(setExtensionUnloadMode, name, 'manual') end
