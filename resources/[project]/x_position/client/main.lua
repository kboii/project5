-- x_position - Client main
-- Resource lifecycle entry point. Position apply/report logic lives in
-- client/position.lua; this file is reserved for future client-side
-- integration (vehicle re-entry, interior enter/exit) once those systems exist.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Config.Debug then
        print('[x_position] Client başlatıldı.')
    end
end)
