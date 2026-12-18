-- gothicadeath | penablox LuaEngine
local WATERMARK_TITLE = "gothdead"
local CROSSHAIR_TITLE = "gothdead"
local CLAN_TAG = "gothicad3ath.lua"
local TANK_KEY, RESOLVER_KEY, PEEK_KEY = "F6", "F7", "LeftAlt"

local function log(message)
    local logger = client and client.log
    if logger then
        logger("[gothicadeath] " .. message)
    else
        print("[gothicadeath] " .. message)
    end
end

if not client or not client.set_event_callback then
    log("Load via penablox Settings > Lua scripts (client API missing).")
    return
end
if not menu or not menu.new_tab then
    log("Native menu API missing.")
    return
end

local function positionVector(x, y)
    if vector then
        return vector(x, y)
    end
    return Vector2.new(x, y)
end

local function rgb(r, g, b)
    if color then
        return color(r, g, b)
    end
    return Color3.fromRGB(r, g, b)
end

local settings = {
    antiAim = false,
    profile = 1,
    yaw = 48,
    body = 86,
    respectManual = true,
    motionProfile = true,
    yawCadence = 9,
    airYawScale = 76,
    crouchYawScale = 91,
    ghost = false,
    resolver = false,
    linkRage = false,
    baseChance = 74,
    spreadBoost = 5,
    jumpScout = true,
    jumpChance = 0,
    jumpDamage = 1,
    resolverMode = 1,
    resolveAfter = 1,
    safeAfter = 1,
    safeDuration = 4,
    useSafePoint = true,
    bodyFallback = 3,
    bodyRecovery = true,
    resolverFeedback = false,
    hud = true,
    hudDetail = true,
    crosshair = true,
    clanTag = true,
    peek = false,
    aiPeek = true,
    peekRange = 6,
    peekWait = 450,
    nativePeekHold = true,
    peekDistance = true,
    peekMarker = true,
}

local function hasMethods(api, names)
    if api == nil then
        return false
    end
    for _, name in ipairs(names) do
        if not api[name] then
            return false
        end
    end
    return true
end

local resetAntiAim = aa and (aa.reset or aa.clear)
local hasAntiAim = hasMethods(aa, { "override_yaw_modifier" }) and resetAntiAim ~= nil
local hasBodyYaw = hasMethods(aa, { "override_body_yaw", "override_desync_limits" })
local hasResolver = hasMethods(rage, {
    "is_resolver_enabled", "set_resolver_enabled", "get_resolver_mode", "set_resolver_mode",
})
local hasSafePoint = hasMethods(plist, { "get", "set" })
local hasRage = hasMethods(rage, { "is_enabled", "override_enabled", "get_hitchance", "override_hitchance" })

-- Angle offsets are evaluated by the engine on its simulation ticks.
local profiles = { "TANK", "Pulse", "Flow", "Steps", "Drift" }
local tankPresets = {
    { name = "Aggressive Tank", profile = 2, yaw = 75, body = 86, cadence = 7, air = 82, crouch = 94 },
    { name = "Heavy Tank", profile = 1, yaw = 63, body = 86, cadence = 11, air = 78, crouch = 95 },
    { name = "Medium Tank", profile = 4, yaw = 45, body = 65, cadence = 9, air = 76, crouch = 91 },
    { name = "Light Tank", profile = 3, yaw = 28, body = 42, cadence = 12, air = 72, crouch = 86 },
    { name = "Drift Tank", profile = 5, yaw = 53, body = 72, cadence = 11, air = 79, crouch = 92 },
}
local steps = { -0.91, -0.42, 0.02, 0.53, 0.93 }
local seed = math.floor(os.clock() * 1000000) % 65521
local fullTurn = 2 * math.pi
local motionScale = 1
local movementLabel = "—"
local movementStart = 1
local movementTarget = 1
local movementChangedAt = 0

local function movementMultiplier(now)
    local progress = math.clamp((now - movementChangedAt) * 7, 0, 1)
    return movementStart + (movementTarget - movementStart) * progress * progress * (3 - 2 * progress)
end

local function sampleMovement()
    if not settings.antiAim then return end
    if not entity or not entity.get_local_player or not entity.get_info then return end
    local player = entity.get_local_player()
    local info = player and entity.get_info(player)
    local multiplier, label = 1, "Standing"
    if not info or not info.is_alive then
        label = "—"
    elseif info.is_in_air or info.state == "Jumping" then
        multiplier, label = settings.airYawScale / 100, "Air"
    elseif info.is_crouching or info.state == "Duck" then
        multiplier, label = settings.crouchYawScale / 100, "Crouch"
    elseif info.state == "Run" then
        multiplier, label = 0.94, "Moving"
    end
    local now = os.clock()
    motionScale = movementMultiplier(now)
    if multiplier ~= movementTarget then
        movementStart, movementTarget, movementChangedAt = motionScale, multiplier, now
    end
    movementLabel = label
end

local function cycleNoise(cycle)
    local hash = (cycle * 139 + seed * 17) % 65521
    return (hash * hash + hash * 73 + 173) % 65521 / 65521
end

local function yawModifier(tick)
    if settings.respectManual and aa.is_manual and aa.is_manual() then
        return 0
    end

    if type(tick) ~= "number" then
        return 0
    end
    local t = tick % 262144
    local cadence = settings.yawCadence
    local cycle = math.floor(t / cadence)
    local noise = cycleNoise(cycle)
    local direction = (noise < 0.5) and -1 or 1
    local phase = (t % cadence) / cadence
    local offset

    if settings.profile == 1 then
        local anchor = math.floor(t / (2 * cadence))
        local sway = 0.13 * math.sin(t * 0.155)
        offset = (cycleNoise(anchor) * 2 - 1) * 0.62 + sway
    elseif settings.profile == 2 then
        offset = direction * (0.50 + 0.32 * noise) + 0.14 * math.sin(phase * fullTurn)
    elseif settings.profile == 3 then
        offset = 0.71 * math.sin(t * 0.157) + 0.29 * math.sin(t * 0.057 + seed % 13)
    elseif settings.profile == 4 then
        offset = steps[math.min(5, 1 + math.floor(noise * 5))] + 0.06 * math.sin(phase * fullTurn)
    else
        local progress = phase * phase * (3 - 2 * phase)
        local left = cycleNoise(cycle) * 2 - 1
        local right = cycleNoise(cycle + 1) * 2 - 1
        offset = (left + (right - left) * progress) * 0.77 + 0.17 * math.sin(phase * fullTurn)
    end

    local amount = settings.motionProfile and motionScale or 1
    return settings.yaw * offset * amount
end

local function setBodyLimit()
    aa.override_desync_limits(settings.body, settings.body)
    aa.override_body_yaw(settings.body > 0)
end

local function setAntiAim(enabled)
    if not hasAntiAim or settings.antiAim == enabled then
        return
    end
    if enabled then
        local ok, err = pcall(function()
            aa.override_yaw_modifier(yawModifier)
            if hasBodyYaw then
                setBodyLimit()
            end
            if settings.ghost and aa.override_show_fake then
                aa.override_show_fake(true)
            end
        end)
        if not ok then
            pcall(resetAntiAim)
            error(err, 0)
        end
    else
        resetAntiAim()
        motionScale, movementStart, movementTarget = 1, 1, 1
        movementLabel = "—"
    end
    settings.antiAim = enabled
end

local function applyTankPreset(preset)
    local priorProfile, priorYaw, priorBody = settings.profile, settings.yaw, settings.body
    local priorCadence, priorAir, priorCrouch = settings.yawCadence, settings.airYawScale, settings.crouchYawScale
    settings.profile, settings.yaw, settings.body = preset.profile, preset.yaw, preset.body
    settings.yawCadence, settings.airYawScale, settings.crouchYawScale = preset.cadence, preset.air, preset.crouch
    local ok, err = pcall(function()
        if settings.antiAim and hasBodyYaw then
            setBodyLimit()
        else
            setAntiAim(true)
        end
    end)
    if not ok then
        settings.profile, settings.yaw, settings.body = priorProfile, priorYaw, priorBody
        settings.yawCadence, settings.airYawScale, settings.crouchYawScale = priorCadence, priorAir, priorCrouch
        if settings.antiAim and hasBodyYaw then
            pcall(setBodyLimit)
        end
        error(err, 0)
    end
end

-- Resolver settings are owned only while the profile is active.
local resolverControls = hasResolver and {
    { read = rage.is_resolver_enabled, write = rage.set_resolver_enabled },
    { read = rage.get_resolver_mode, write = rage.set_resolver_mode },
    { read = rage.get_resolver_miss_limit, write = rage.set_resolver_miss_limit },
    { read = rage.get_resolver_baim_after_misses, write = rage.set_resolver_baim_after_misses },
} or {}
if hasRage then
    resolverControls[5] = { read = rage.is_enabled, write = rage.override_enabled }
    resolverControls[6] = { read = rage.get_hitchance, write = rage.override_hitchance }
    if rage.get_min_damage and rage.override_min_damage then
        resolverControls[7] = { read = rage.get_min_damage, write = rage.override_min_damage }
    end
end

for index = 3, 4 do
    local control = resolverControls[index]
    if control and (not control.read or not control.write) then
        resolverControls[index] = nil
    end
end

local function writeResolver(control, value)
    local current = control.read()
    if control.applied == nil or current ~= control.applied then
        control.previous = current
    end
    if current ~= value then
        control.write(value)
    end
    control.applied = value
end

local SAFE_POINT = "Override safe point"
local BODY_AIM = "Force body aim"
local SHOT_LIFETIME = 8
local resolverModes = { "Adaptive", "Freestanding", "Brute-force" }
local resolverPresets = {
    { name = "Maximum", mode = 1, resolveAfter = 1, safeAfter = 1, bodyFallback = 3, duration = 4, recovery = true },
    { name = "Precision", mode = 1, resolveAfter = 1, safeAfter = 2, bodyFallback = 0, duration = 5, recovery = false },
    { name = "Balanced", mode = 2, resolveAfter = 3, safeAfter = 3, bodyFallback = 0, duration = 2, recovery = false },
}
local records = {}
local shots = {}
local roundSerial = 0
local feedback = { hits = 0, misses = 0 }
local spreadCount, spreadUntil, lastSpreadId = 0, 0, -math.huge

local function restoreControl(control)
    if not control or control.applied == nil then return end
    local ok, current = pcall(control.read)
    if ok and current == control.applied and control.previous ~= nil then
        pcall(control.write, control.previous)
    end
    control.applied, control.previous = nil, nil
end

local aimUsers = { jump = false, peek = false }
local function syncRage(now, active)
    if not hasRage then return end
    local linked = active and settings.linkRage
    if not linked then spreadCount, spreadUntil = 0, 0 end
    if now >= spreadUntil then spreadCount = 0 end
    if linked or aimUsers.jump then
        local chance = aimUsers.jump and settings.jumpChance or math.min(95, settings.baseChance + settings.spreadBoost * spreadCount)
        if resolverControls[6].applied ~= chance then writeResolver(resolverControls[6], chance) end
    else
        restoreControl(resolverControls[6])
    end
    local damage = resolverControls[7]
    if damage and aimUsers.jump then
        if damage.applied ~= settings.jumpDamage then writeResolver(damage, settings.jumpDamage) end
    else
        restoreControl(damage)
    end
    if linked or aimUsers.jump or aimUsers.peek then
        if resolverControls[5].applied == nil then writeResolver(resolverControls[5], true) end
    else
        restoreControl(resolverControls[5])
    end
end

local function isForced(value)
    return value == true or value == "Force"
end

local function syncTargetFlag(record, flag, wanted)
    local owned = record.overrides[flag]
    if wanted then
        local current = plist.get(record.subject, flag)
        if not isForced(current) then
            plist.set(record.subject, flag, "Force")
            record.overrides[flag] = { previous = current }
        end
    elseif owned then
        if isForced(plist.get(record.subject, flag)) then
            local previous = owned.previous
            if previous == nil then previous = "-" end
            plist.set(record.subject, flag, previous)
        end
        record.overrides[flag] = nil
    end
end

local function releaseTargetOverrides(record)
    if hasSafePoint then
        pcall(syncTargetFlag, record, SAFE_POINT, false)
        pcall(syncTargetFlag, record, BODY_AIM, false)
    end
end

local function countResolverMisses(record, now)
    if not record then return 0 end
    local count = 0
    for id, shotTime in pairs(record.angleMisses) do
        if id <= record.resetId or now - shotTime > settings.safeDuration then
            record.angleMisses[id] = nil
        else
            count = count + 1
        end
    end
    return count
end

local function syncTargetOverrides(record, now)
    if not hasSafePoint then return end
    local misses = countResolverMisses(record, now)
    local recovery = settings.bodyRecovery and now < (record.safeUntil or 0)
    syncTargetFlag(record, SAFE_POINT, settings.useSafePoint and (misses >= settings.safeAfter or recovery))
    local threshold = settings.bodyFallback
    local useBody = threshold > 0 and misses >= threshold
    -- Sample only the active opponent one miss before the normal fallback.
    if settings.linkRage and threshold >= 2 and misses == threshold - 1 and record.player
        and rage.get_target and rage.get_damage and rage.get_min_damage and client.eye_position then
        local target = rage.get_target()
        if target and target.player == record.player then
            local ok, better = pcall(function()
                local chest = rage.get_hitchance(record.player, "chest")
                local head = rage.get_hitchance(record.player, "head")
                if chest < (resolverControls[6].applied or settings.baseChance) or chest < head + 15 then return false end
                local damage = rage.get_damage(client.eye_position(), record.player, "chest")
                return damage > 0 and damage >= rage.get_min_damage()
            end)
            useBody = ok and better
        end
    end
    syncTargetFlag(record, BODY_AIM, useBody)
end

local function nativeBodyThreshold()
    if hasSafePoint then return 0 end
    if settings.useSafePoint then return settings.safeAfter end
    return 0
end

local function forgetTarget(key)
    local record = key and records[key]
    if record then
        releaseTargetOverrides(record)
        records[key] = nil
    end
end

local function clearResolverHistory()
    for _, record in pairs(records) do
        releaseTargetOverrides(record)
    end
    records = {}
    shots = {}
    feedback.hits, feedback.misses = 0, 0
    spreadCount, spreadUntil, lastSpreadId = 0, 0, -math.huge
end

local function restoreResolverControls()
    syncRage(os.clock(), false)
    for index = 4, 1, -1 do
        restoreControl(resolverControls[index])
    end
end

local function setResolver(enabled)
    if not hasResolver or settings.resolver == enabled then
        return
    end
    if enabled then
        local ok, err = pcall(function()
            writeResolver(resolverControls[1], true)
            syncRage(os.clock(), true)
            writeResolver(resolverControls[2], resolverModes[settings.resolverMode])
            if resolverControls[3] then
                writeResolver(resolverControls[3], settings.resolveAfter)
            end
            if resolverControls[4] then
                writeResolver(resolverControls[4], nativeBodyThreshold())
            end
        end)
        if not ok then
            restoreResolverControls()
            error(err, 0)
        end
    else
        clearResolverHistory()
        restoreResolverControls()
    end
    settings.resolver = enabled
end

local function playerFor(slot)
    if slot ~= nil and entity and entity.get_player then
        return entity.get_player(slot)
    end
    return nil
end

local function targetKey(slot, player)
    if type(slot) == "number" then
        return slot
    end
    if player and entity and entity.get_player_slot then
        local ok, index = pcall(entity.get_player_slot, player)
        if ok and type(index) == "number" then return index end
    end
    return player
end

local function currentTarget()
    local target = rage and rage.get_target and rage.get_target()
    if not target then
        return nil, nil, nil
    end
    local player = target.player or playerFor(target.slot)
    return target, player, targetKey(target.slot, player)
end

local function adaptResolver(key, now)
    if not settings.resolver or not resolverControls[3] then
        return 0
    end
    local recent = countResolverMisses(key and records[key], now)
    local control = resolverControls[3]
    local desired = math.max(1, settings.resolveAfter - recent)
    if control.applied ~= desired then writeResolver(control, desired) end
    return recent
end

local function finishShot(event, hit)
    if not settings.resolver or not event or type(event.id) ~= "number" then
        return
    end
    local shot = shots[event.id]
    if shot and type(event.target) == "number" and type(shot.key) == "number" and event.target ~= shot.key then
        return
    end
    shots[event.id] = nil
    local now = os.clock()
    if not shot or records[shot.key] ~= shot.record or now - shot.time > SHOT_LIFETIME then
        return
    end

    local record = shot.record
    local reason = type(event.reason) == "string" and event.reason:lower() or nil
    if settings.linkRage and shot.linked and event.id > lastSpreadId and (hit or reason == "spread") then
        lastSpreadId = event.id
        if hit or now >= spreadUntil then spreadCount = 0 end
        if not hit then
            spreadCount = math.min(2, spreadCount + 1)
            spreadUntil = now + 1.5
        end
        syncRage(now, true)
    end
    if hit or reason == "death" then
        if event.id <= record.resetId then return end
        local hitbox = type(event.hitbox) == "string" and event.hitbox:lower() or ""
        local bodyHit = hitbox == "chest" or hitbox == "pelvis" or hitbox == "stomach" or hitbox == "body"
        local activeBody = record.overrides[BODY_AIM] ~= nil
        local targetAlive = type(event.health_remaining) ~= "number" or event.health_remaining > 0
        if hit then feedback.hits = feedback.hits + 1 end
        record.resetId = math.max(record.resetId, event.id)
        record.safeUntil = 0
        if hit and bodyHit and activeBody and targetAlive and settings.bodyRecovery then
            record.safeUntil = now + math.min(settings.safeDuration, 0.80)
        end
    elseif reason == "resolver" and event.id > record.resetId then
        record.angleMisses[event.id] = shot.time
        feedback.misses = feedback.misses + 1
    else
        return
    end
    syncTargetOverrides(record, now)
    local _, _, currentKey = currentTarget()
    if currentKey == shot.key then
        adaptResolver(currentKey, now)
    end
end

local onPeekShot
if hasResolver or hasRage then
    client.set_event_callback("aim_fire", function(event)
        if onPeekShot then onPeekShot() end
        if not settings.resolver or not event or type(event.id) ~= "number" then
            return
        end
        local player = event.player or playerFor(event.target)
        local key = targetKey(event.target, player)
        if key == nil then
            return
        end
        local record = records[key]
        if record and player and record.player and player ~= record.player then
            forgetTarget(key)
            record = nil
        end
        if not record then
            record = { subject = player or key, player = player, resetId = -math.huge,
                angleMisses = {}, overrides = {} }
            records[key] = record
        elseif player and not record.player then
            releaseTargetOverrides(record)
            record.subject, record.player = player, player
            syncTargetOverrides(record, os.clock())
        end
        shots[event.id] = { key = key, record = record, time = os.clock(), linked = settings.linkRage }
    end)
    client.set_event_callback("aim_hit", function(event)
        finishShot(event, true)
    end)
    client.set_event_callback("aim_miss", function(event)
        finishShot(event, false)
    end)
    client.set_event_callback("player_spawn", function(event)
        if event then forgetTarget(targetKey(event.slot, event.player)) end
    end)
end

local function resetRound()
    roundSerial = roundSerial + 1
    clearResolverHistory()
    if settings.resolver then syncRage(os.clock(), true) end
end

client.set_event_callback("round_start", resetRound)
client.set_event_callback("round_end", resetRound)

-- Native SynUI controls. Drawing is reserved for in-game indicators.
local tab = menu.new_tab("gothicadeath", "rbxassetid://10734975692")
local header = tab:new_section("gothicadeath", "Left")
local titles = { "Resolver", "Anti Aim", "Visual", "Misc" }
local selector = header:new_combobox("Section", titles, titles[1])
local tankSection, resolverSection, visualSection, peekSection
local tankExtra, resolverExtra, visualExtra, peekExtra
local refreshPage
if selector.set_visible or selector._elem then
    local main = tab:new_section("Main", "Left")
    local extra = tab:new_section("Extra", "Right")
    local pages, selected = {}, nil
    local function visible(item, show)
        if item.set_visible then pcall(item.set_visible,item,show) end
        if type(item)=="table" and item._elem and item._elem.Row then
            pcall(function() item._elem.Row.Visible=show end)
        end
    end
    local function section(panel, title)
        local proxy = {}
        pages[title] = pages[title] or {}
        for _, method in ipairs({"new_label","new_button","new_toggle","new_slider","new_combobox","new_keybind","new_colorpicker"}) do
            local name=method
            proxy[name]=function(_, ...)
                local item=panel[name](panel,...)
                if item then
                    table.insert(pages[title],item)
                    visible(item,title==selector:get())
                end
                return item
            end
        end
        return proxy
    end
    local function page(title)
        return section(main,title),section(extra,title)
    end
    resolverSection,resolverExtra=page(titles[1])
    tankSection,tankExtra=page(titles[2])
    visualSection,visualExtra=page(titles[3])
    peekSection,peekExtra=page(titles[4])
    refreshPage=function(force)
        local choice=selector:get()
        if not pages[choice] then choice=titles[1] end
        if choice==selected and not force then return end
        selected=choice
        for title,items in pairs(pages) do
            for _,item in ipairs(items) do visible(item,title==choice) end
        end
    end
    selector:set_callback(function() refreshPage(false) end)
else
    tankSection = tab:new_section("TANK", "Left")
    resolverSection = tab:new_section("Resolver", "Right")
    visualSection = tab:new_section("Visuals", "Left")
    peekSection = tab:new_section("Peek Guide", "Right")
    tankExtra,resolverExtra,visualExtra,peekExtra=tankSection,resolverSection,visualSection,peekSection
end
local controls = {}
local syncing = false

local function refreshControls()
    syncing = true
    for _, control in ipairs(controls) do
        local expected = control.read()
        if control.handle:get() ~= expected then
            control.handle:set(expected, true)
        end
    end
    syncing = false
end

local function applyChange(change, value)
    local ok, err = pcall(change, value)
    if not ok then log(tostring(err)) end
    local syncOk, syncErr = pcall(refreshControls)
    syncing = false
    if not syncOk then log(tostring(syncErr)) end
end

local function bindControl(handle, read, apply)
    controls[#controls + 1] = { handle = handle, read = read }
    handle:set_callback(function()
        if syncing then return end
        applyChange(apply, handle:get())
    end)
end

local function toggleControl(section, label, key, apply)
    local handle = section:new_toggle(label, settings[key])
    bindControl(handle, function() return settings[key] end, function(value)
        if apply then apply(value) else settings[key] = value end
    end)
end

local function sliderControl(section, label, key, low, high, suffix, apply)
    local handle = section:new_slider(label, low, high, settings[key], 0, suffix)
    bindControl(handle, function() return settings[key] end, function(value)
        if type(value) ~= "number" then return end
        local before = settings[key]
        settings[key] = math.floor(math.clamp(value, low, high) + 0.5)
        if apply then
            local ok, err = pcall(apply)
            if not ok then
                settings[key] = before
                error(err, 0)
            end
        end
    end)
end

local function modeControl(section, label, key, choices, apply)
    local handle = section:new_combobox(label, choices, choices[settings[key]])
    bindControl(handle, function() return choices[settings[key]] end, function(value)
        for index, name in ipairs(choices) do
            if value == name then
                local before = settings[key]
                settings[key] = index
                if apply then
                    local ok, err = pcall(apply)
                    if not ok then
                        settings[key] = before
                        error(err, 0)
                    end
                end
                break
            end
        end
    end)
end

if hasAntiAim then
    toggleControl(tankSection, "Enable Anti-Aim [" .. TANK_KEY .. "]", "antiAim", setAntiAim)
    modeControl(tankSection, "Yaw profile", "profile", profiles)
    sliderControl(tankSection, "Yaw range", "yaw", 0, 75, " deg")
    sliderControl(tankSection, "Yaw cadence", "yawCadence", 5, 18, " ticks")
    if hasBodyYaw then
        sliderControl(tankSection, "Body yaw limit", "body", 0, 86, " deg", function()
            if settings.antiAim then setBodyLimit() end
        end)
    end
    toggleControl(tankExtra, "Respect manual yaw", "respectManual")
    toggleControl(tankExtra, "Movement adaptation", "motionProfile")
    sliderControl(tankExtra, "Air yaw range", "airYawScale", 50, 100, "%")
    sliderControl(tankExtra, "Crouch yaw range", "crouchYawScale", 50, 100, "%")
    if aa.override_show_fake then
        toggleControl(tankExtra, "Show fake model", "ghost", function(value)
            if settings.antiAim then aa.override_show_fake(value) end
            settings.ghost = value
        end)
    end
    for _, preset in ipairs(tankPresets) do
        tankExtra:new_button(preset.name, function()
            applyChange(function() applyTankPreset(preset) end)
        end)
    end
else
    tankSection:new_label("Anti-Aim API is unavailable in this build.")
end

local function refreshResolverSettings()
    if not settings.resolver then return end
    syncRage(os.clock(), true)
    writeResolver(resolverControls[2], resolverModes[settings.resolverMode])
    if resolverControls[4] then
        writeResolver(resolverControls[4], nativeBodyThreshold())
    end
    local _, _, key = currentTarget()
    local now = os.clock()
    adaptResolver(key, now)
    if hasSafePoint then
        for _, record in pairs(records) do syncTargetOverrides(record, now) end
    end
end

local function applyResolverPreset(preset)
    local mode, threshold = settings.resolverMode, settings.resolveAfter
    local safeAfter, duration, safePoint = settings.safeAfter, settings.safeDuration, settings.useSafePoint
    local bodyFallback, recovery = settings.bodyFallback, settings.bodyRecovery
    settings.resolverMode, settings.resolveAfter = preset.mode, preset.resolveAfter
    settings.safeAfter, settings.safeDuration, settings.useSafePoint = preset.safeAfter, preset.duration, true
    settings.bodyFallback = preset.bodyFallback
    settings.bodyRecovery = preset.recovery
    local ok, err = pcall(function()
        if settings.resolver then refreshResolverSettings() else setResolver(true) end
    end)
    if not ok then
        settings.resolverMode, settings.resolveAfter = mode, threshold
        settings.safeAfter, settings.safeDuration, settings.useSafePoint = safeAfter, duration, safePoint
        settings.bodyFallback = bodyFallback
        settings.bodyRecovery = recovery
        pcall(refreshResolverSettings)
        error(err, 0)
    end
end

if hasResolver then
    toggleControl(resolverSection, "Enable Resolver [" .. RESOLVER_KEY .. "]", "resolver", setResolver)
    if hasRage then
        local function linkProfile(value, preset)
            local linked, base, boost = settings.linkRage, settings.baseChance, settings.spreadBoost
            settings.linkRage = value
            if preset then settings.baseChance, settings.spreadBoost = 74, 5 end
            local ok, err = pcall(function()
                if preset then applyResolverPreset(resolverPresets[1])
                else refreshResolverSettings() end
            end)
            if not ok then
                settings.linkRage, settings.baseChance, settings.spreadBoost = linked, base, boost
                pcall(refreshResolverSettings)
                error(err, 0)
            end
        end
        resolverSection:new_button("Rage + Resolver", function()
            applyChange(function() linkProfile(true, true) end)
        end)
        toggleControl(resolverSection, "Link Ragebot to Resolver", "linkRage", linkProfile)
        sliderControl(resolverSection, "Base hitchance", "baseChance", 40, 95, "%", refreshResolverSettings)
        sliderControl(resolverSection, "Spread boost per miss", "spreadBoost", 0, 10, "%", refreshResolverSettings)
    end
    modeControl(resolverSection, "Resolver mode", "resolverMode", resolverModes, refreshResolverSettings)
    if resolverControls[3] then
        sliderControl(resolverSection, "Angle cycle threshold", "resolveAfter", 1, 5, " shots", refreshResolverSettings)
    end
    if hasSafePoint or resolverControls[4] then
        local thresholdLabel = hasSafePoint and "Safe point threshold" or "Body aim threshold"
        sliderControl(resolverExtra, thresholdLabel, "safeAfter", 1, 5, " shots", refreshResolverSettings)
        local filterLabel = hasSafePoint and "Filter resolver misses" or "Native body aim fallback"
        toggleControl(resolverExtra, filterLabel, "useSafePoint", function(value)
            settings.useSafePoint = value
            refreshResolverSettings()
        end)
    end
    if hasSafePoint then
        sliderControl(resolverExtra, "Body aim fallback (0 = off)", "bodyFallback", 0, 5, " shots", refreshResolverSettings)
        toggleControl(resolverExtra, "Keep safe point briefly after body hit", "bodyRecovery", function(value)
            settings.bodyRecovery = value
            refreshResolverSettings()
        end)
    end
    sliderControl(resolverExtra, "Recovery window", "safeDuration", 1, 8, " s", refreshResolverSettings)
    for _, preset in ipairs(resolverPresets) do
        resolverSection:new_button(preset.name, function()
            applyChange(function() applyResolverPreset(preset) end)
        end)
    end
    resolverExtra:new_button("Reset adaptive history", function()
        applyChange(function()
            clearResolverHistory()
            refreshResolverSettings()
        end)
    end)
else
    resolverSection:new_label("Resolver API is unavailable in this build.")
end

local hasDrawing = Drawing and Drawing.new
if hasDrawing then
    toggleControl(visualSection, "Watermark", "hud")
    toggleControl(visualSection, "FPS and ping", "hudDetail")
    toggleControl(visualExtra, "Crosshair indicators", "crosshair")
    toggleControl(visualExtra, "Resolver feedback counters", "resolverFeedback")
else
    visualSection:new_label("Drawing API is unavailable in this build.")
end

local writeClanTag = (clantag and clantag.set) or client.set_clantag or set_clantag
local writeClanFrames = clantag and clantag.set_frames
local readClanTag = (clantag and clantag.get) or client.get_clantag or get_clantag
local clearClanTag = (clantag and clantag.reset) or client.reset_clantag or reset_clantag
local ownsClanTag = false
local canSetClanTag = writeClanTag or (writeClanFrames and clearClanTag)
local clanFrames, ownedClanFrames = {}, { [""] = true }
local CLAN_FRAME_INTERVAL = 0.18

local function addClanFrame(text)
    clanFrames[#clanFrames + 1] = text
    ownedClanFrames[text] = true
end

for index = 1, #CLAN_TAG do addClanFrame(CLAN_TAG:sub(1, index)) end
for _ = 1, 5 do addClanFrame(CLAN_TAG) end
for index = 2, #CLAN_TAG do addClanFrame(CLAN_TAG:sub(index)) end
for _ = 1, 4 do addClanFrame("") end

local function setClanTag(enabled)
    if enabled then
        if not ownsClanTag then
            if writeClanFrames then
                writeClanFrames(clanFrames, CLAN_FRAME_INTERVAL)
            else
                writeClanTag(CLAN_TAG, "typewriter", CLAN_FRAME_INTERVAL)
            end
            ownsClanTag = true
        end
    elseif ownsClanTag then
        if not readClanTag or ownedClanFrames[readClanTag()] then
            if clearClanTag then clearClanTag() else writeClanTag("", "static") end
        end
        ownsClanTag = false
    end
    settings.clanTag = enabled
end

if canSetClanTag then toggleControl(visualExtra, "Clan tag", "clanTag", setClanTag) end

local function findNativePeek()
    if not ui or not ui.list or not ui.reference then return nil end
    local paths = ui.list()
    if type(paths) ~= "table" then return nil end
    for _, path in ipairs(paths) do
        if type(path) == "string" then
            local plain = path:gsub("%s*%[[^%]]+%]%s*$", "")
            local leaf = plain:match("([^>]+)$")
            leaf = leaf and leaf:match("^%s*(.-)%s*$") or ""
            local label = leaf:lower()
            local peek = label == "peek assist" or label == "auto peek" or label == "quick peek assist"
            if peek then
                local flag = path:match("%[([^%]]+)%]%s*$")
                local ok, ref = pcall(ui.reference, flag or plain)
                if flag and (not ok or not ref) then ok, ref = pcall(ui.reference, plain) end
                if ok and ref and type(ref:get()) == "boolean" then return ref end
            end
        end
    end
end

local function optionalRead(fn,...)
    if type(fn) ~= "function" then return nil end
    local ok,value = pcall(fn,...)
    if ok then return value end
end

local function compactName(value)
    return tostring(value or ""):lower():gsub("[^%w]","")
end

local fireNames = {autofire=true,automaticfire=true,autoshoot=true,automaticshoot=true,
    automaticshooting=true,autoshooting=true}
local function discoverFire()
    if not ui or not ui.reference then return end
    local list = optionalRead(ui.list)
    if type(list) ~= "table" then return end
    local best, score = nil,0
    local function consider(path, flag)
        if type(path) ~= "string" then return end
        local plain = path:gsub("%s*%[[^%]]+%]%s*$","")
        local label = compactName(plain:match("([^>/]+)$"))
        local key = flag or path:match("%[([^%]]+)%]%s*$")
        local id = compactName(key)
        local full = compactName(plain) .. id
        if full:find("legit",1,true) or full:find("triggerbot",1,true) then return end
        local combat = full:find("rage",1,true) or full:find("combat",1,true) or full:find("aimbot",1,true)
        local match = fireNames[label] or fireNames[id]
        if not match and combat then
            for suffix in pairs(fireNames) do
                if id:sub(-#suffix) == suffix then match=true break end
            end
        end
        if not match then return end
        local rank = combat and 2 or 1
        if rank <= score then return end
        local ref = key and optionalRead(ui.reference,key)
        if not ref or type(optionalRead(ref.get,ref)) ~= "boolean" then ref=optionalRead(ui.reference,plain) end
        if ref and type(optionalRead(ref.get,ref))=="boolean" and ref.set then best,score=ref,rank end
    end
    for _,path in ipairs(list) do consider(path) end
    for path in pairs(list.paths or {}) do consider(path) end
    for flag in pairs(list.flags or {}) do consider(flag,flag) end
    return best
end

-- Keep the native toggle shared until both features release it.
local fireRef, ownedFire, nextLookup = nil,nil,0
local function syncFire(now)
    if not aimUsers.jump and not aimUsers.peek then
        if ownedFire then
            local ref=ownedFire
            ownedFire=nil
            if optionalRead(ref.get,ref)==true then pcall(ref.set,ref,false) end
        end
        nextLookup=0
        return
    end
    if not fireRef and now >= nextLookup then
        nextLookup=now+0.25
        fireRef=optionalRead(discoverFire)
    end
    local ref=fireRef
    if not ref then return end
    local value=optionalRead(ref.get,ref)
    if value==false then
        ownedFire=ref
        pcall(ref.set,ref,true)
    elseif value==nil then
        fireRef=nil
    end
end

local function requestAim(source, enabled)
    if aimUsers[source] == enabled then return end
    aimUsers[source] = enabled
    local now=os.clock()
    syncRage(now,settings.resolver)
    syncFire(now)
end

local function inAir(state)
    return state=="InAir" or state=="Jumping" or state=="Freefall" or state=="Falling"
end

local function isScout(value)
    local name=compactName(value)
    return name=="scout" or name=="ssg08" or name=="ssg8" or name=="weaponscout"
        or name=="weaponssg08" or name=="scoutssg08" or name=="ssg08scout"
end

local function scoutReady(player,info)
    local gun=optionalRead(weapon and weapon.get_active)
    if type(gun)~="table" or (not gun.name and not gun.id) then gun=optionalRead(client.get_weapon) end
    local name,id,ammo
    if type(gun)=="table" then
        if gun.is_reloading==true then return false end
        name,id,ammo=gun.name,gun.id,tonumber(gun.ammo)
    elseif type(gun)=="string" then name=gun end
    if not name and type(id)~="string" then
        name=optionalRead(entity.get_player_weapon_name,player) or (info and info.weapon_name)
    end
    if not (isScout(name) or isScout(id)) then return false end
    if ammo==nil then ammo=tonumber(optionalRead(weapon and weapon.get_ammo)) end
    return (ammo==nil or ammo>0) and optionalRead(weapon and weapon.is_reloading)~=true
end

local function shouldJump()
    if not settings.jumpScout or (ui and ui.is_menu_open and ui.is_menu_open())
        or (input and input.is_typing and input.is_typing()) then return false end
    local player=entity.get_local_player()
    if not player then return false end
    local info=optionalRead(entity.get_info,player)
    if optionalRead(entity.is_alive,player)==false or (info and info.is_alive==false) then return false end
    local air=info and (info.is_in_air==true or inAir(info.state))
    if not air and movement then
        local grounded=optionalRead(movement.is_grounded,player)
        if grounded==nil then grounded=optionalRead(movement.is_grounded) end
        air=grounded==false or inAir(optionalRead(movement.get_state,player))
    end
    return air==true and scoutReady(player,info)
end

local nextJumpCheck=0
local function sampleJump()
    local active=shouldJump()
    requestAim("jump",active)
    if not active then nextJumpCheck=0 return end
    local now=os.clock()
    if now<nextJumpCheck then return end
    nextJumpCheck=now+0.05
    for index=5,7 do
        local control=resolverControls[index]
        if control and control.applied~=nil and optionalRead(control.read)~=control.applied then
            pcall(control.write,control.applied)
        end
    end
    syncFire(now)
end

local canJump = hasRage and entity and entity.get_local_player and (entity.get_info or movement)
    and (entity.get_info or entity.get_player_weapon_name or client.get_weapon or (weapon and weapon.get_active))
if canJump then
    toggleControl(peekSection,"Jump Scout","jumpScout",function(value)
        settings.jumpScout = value
        if not value then requestAim("jump",false) end
    end)
    sliderControl(peekSection,"Air hitchance","jumpChance",0,95,"%",function()
        if aimUsers.jump then syncRage(os.clock(),settings.resolver) end
    end)
    if resolverControls[7] then
        sliderControl(peekSection,"Air min damage","jumpDamage",1,100," dmg",function()
            if aimUsers.jump then syncRage(os.clock(),settings.resolver) end
        end)
    end
    peekSection:new_label("SSG 08  /  0% allows low-chance shots.")
else
    peekSection:new_label("Jump Scout requires weapon and movement APIs.")
end

local peekBind = peekSection:new_keybind("Peek bind [Left Alt]", "Hold", PEEK_KEY)
-- AI Peek adapted from the supplied dreamkall v2 module.
local dreamPaint, dreamShutdown
local function installDreamPeek()

    local sharedState = {}
    local vector = positionVector
    local globals = globals or {realtime = os.clock}
    local playersService = game:GetService("Players")
    local workspaceService = game:GetService("Workspace")
    local runServiceService = game:GetService("RunService")
    local localPlayer = playersService.LocalPlayer
    local enabledCtrl = peekSection:new_toggle("AI Peek", true)
    local peekBindBind = peekBind
    local distanceCtrl = peekSection:new_slider("Max peek distance", 3, 22, 10, 0, " st")
    local stepCtrl = peekSection:new_slider("Scan step", 1, 4, 1, 0, " st")
    local minDmgCtrl = peekSection:new_slider("Min damage", 1, 100, 15, 0, " dmg")
    local headOnlyCtrl = peekSection:new_toggle("Head only", true)
    local wallbangPeekCtrl = peekSection:new_toggle("Wallbang peek (rage.get_damage)", true)
    local predictMoveCtrl = peekExtra:new_toggle("Predict enemy movement", true)
    local edgeRefineCtrl = peekExtra:new_toggle("Binary edge refine", true)
    local waitDtShotCtrl = peekExtra:new_toggle("Wait for DT 2nd shot", true)
    local counterStrafeCtrl = peekExtra:new_toggle("Counter-strafe brake", true)
    local radialScanCtrl = peekExtra:new_toggle("360° radial scan (8 dirs)", true)
    local dtTeleportCtrl = peekExtra:new_toggle("DT teleport on retreat", true)
    local showRangeCtrl = peekExtra:new_toggle("Show 3D anchor & line", true)
    local chimeraPeekColorColor = peekExtra:new_colorpicker("AI Peek color", Color3.fromRGB(174, 92, 255))
    local fdBrakeState = {
        cleaned = false,
        phase = "idle",
        wasHeld = false,
        origin = nil,
        dest = nil,
        eyeOffset = Vector3.new(0, 1.5, 0),
        eyeHeight = 4.5,
        destEyeY = nil,
        nextScan = 0,
        nextOutCheck = 0,
        lostTargetCount = 0,
        deadline = 0,
        fired = false,
        firstShotTime = nil,
        brakeUntil = 0,
        stuckSince = nil,
        outStuckSince = nil,
        arrivedAt = nil,
        targetName = "",
        targetPlr = nil,
        targetOrigPos = nil,
        hitPoint = nil,
        isPredTarget = false,
        scanJob = nil,
        outCharFilter = nil,
        retreatStart = 0,
        teleported = false,
        wepTrack = { id = nil, ammo = nil, nextFireAt = 0 },
        waitReason = nil,
    }
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.RespectCanCollide = true
    local rayParams2 = RaycastParams.new()
    rayParams2.FilterType = Enum.RaycastFilterType.Exclude
    rayParams2.RespectCanCollide = true
    local tbl = {}
    for i = 1, 16 do
        local iCopyCalcCalc = (i - 1) * (math.pi * 2 / 16)
        tbl[i] = { math.cos(iCopyCalcCalc), math.sin(iCopyCalcCalc) }
    end
    local ringTbl = {
        ring = {},
        rangeRing = {},
        box = {},
        line = Drawing.new("Line"),
        dot = Drawing.new("Circle"),
        shotLine = Drawing.new("Line"),
        shotDot = Drawing.new("Circle"),
        label = Drawing.new("Text"),
    }
    for i = 1, 16 do
        local lineDraw = Drawing.new("Line")
        lineDraw.Thickness = 1.6
        lineDraw.Color = Color3.fromRGB(177, 108, 255)
        lineDraw.Visible = false
        ringTbl.ring[i] = lineDraw
    end
    for i = 1, 16 do
        local lineDraw = Drawing.new("Line")
        lineDraw.Thickness = 1.1
        lineDraw.Transparency = 0.35
        lineDraw.Color = Color3.fromRGB(174, 92, 255)
        lineDraw.Visible = false
        ringTbl.rangeRing[i] = lineDraw
    end
    for i = 1, 12 do
        local lineDraw = Drawing.new("Line")
        lineDraw.Thickness = 1.5
        lineDraw.Color = Color3.fromRGB(174, 92, 255)
        lineDraw.Visible = false
        ringTbl.box[i] = lineDraw
    end
    ringTbl.line.Thickness = 1.8
    ringTbl.line.Color = Color3.fromRGB(193, 128, 255)
    ringTbl.line.Visible = false
    ringTbl.dot.Radius = 4
    ringTbl.dot.Filled = true
    ringTbl.dot.NumSides = 16
    ringTbl.dot.Color = Color3.fromRGB(193, 128, 255)
    ringTbl.dot.Visible = false
    ringTbl.shotLine.Thickness = 1.6
    ringTbl.shotLine.Color = Color3.fromRGB(174, 92, 255)
    ringTbl.shotLine.Visible = false
    ringTbl.shotDot.Radius = 3.5
    ringTbl.shotDot.Filled = true
    ringTbl.shotDot.NumSides = 12
    ringTbl.shotDot.Color = Color3.fromRGB(174, 92, 255)
    ringTbl.shotDot.Visible = false
    ringTbl.label.Size = 14
    ringTbl.label.Center = true
    ringTbl.label.Outline = true
    ringTbl.label.Color = Color3.fromRGB(225, 197, 255)
    ringTbl.label.Visible = false

    local function doNew(arg1)
        return Vector3.new(arg1.X, 0, arg1.Z)
    end

    local function helperFn(playerHealth)
        return type(playerHealth) == "number" and playerHealth == playerHealth and math.abs(playerHealth) < math.huge
    end

    local function doGetLocalPlayer()
        local localPlayer2 = entity and entity.get_local_player and entity.get_local_player()
        if not localPlayer2 or not entity.is_alive(localPlayer2) then
            return nil
        end
        local character = localPlayer and localPlayer.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        local pos = (rootPart and rootPart.Position) or (entity.get_player_position and entity.get_player_position(localPlayer2))
        if not pos then
            return nil
        end
        local playerVelocity = (entity.get_player_velocity and entity.get_player_velocity(localPlayer2)) or (rootPart and rootPart.AssemblyLinearVelocity) or Vector3.zero
        return localPlayer2, character, pos, playerVelocity
    end

    local function updateKeysDown()
        if fdBrakeState.virt and fdBrakeState.keysDown then
            for key, keysDownItem in pairs(fdBrakeState.keysDown) do
                if keysDownItem then
                    pcall(function() fdBrakeState.virt:SendKey(false, Enum.KeyCode[key], false) end)
                end
            end
        end
        fdBrakeState.keysDown = {}
    end

    local function updateKeysDown2(tbl2)
        if not fdBrakeState.virt then
            pcall(function()
                fdBrakeState.virt = game:GetService("UserInputService"):CreateVirtualInput()
            end)
        end
        if not fdBrakeState.virt then
            fdBrakeState.waitReason = "INPUT UNAVAILABLE"
            return
        end
        fdBrakeState.keysDown = fdBrakeState.keysDown or {}
        for _, item in ipairs({ "W", "A", "S", "D" }) do
            local cond = tbl2[item] == true
            local cond2 = fdBrakeState.keysDown[item] == true
            if cond ~= cond2 then
                pcall(function() fdBrakeState.virt:SendKey(cond, Enum.KeyCode[item], false) end)
                fdBrakeState.keysDown[item] = cond or nil
            end
        end
    end

    local function updatePhase()
        fdBrakeState.phase = "idle"
        fdBrakeState.origin = nil
        fdBrakeState.dest = nil
        fdBrakeState.destEyeY = nil
        fdBrakeState.fired = false
        fdBrakeState.firstShotTime = nil
        fdBrakeState.brakeUntil = 0
        fdBrakeState.stuckSince = nil
        fdBrakeState.outStuckSince = nil
        fdBrakeState.arrivedAt = nil
        fdBrakeState.nextOutCheck = 0
        fdBrakeState.lostTargetCount = 0
        fdBrakeState.targetName = ""
        fdBrakeState.targetPlr = nil
        fdBrakeState.targetOrigPos = nil
        fdBrakeState.hitPoint = nil
        fdBrakeState.isPredTarget = false
        fdBrakeState.scanJob = nil
        fdBrakeState.outCharFilter = nil
        fdBrakeState.retreatStart = 0
        fdBrakeState.teleported = false
        sharedState.aiPeekActive = false
        sharedState.aiPeekPhase = "idle"
        updateKeysDown()
    end

    local function updatePhase2(now)
        fdBrakeState.phase = "scan"
        fdBrakeState.dest = nil
        fdBrakeState.destEyeY = nil
        fdBrakeState.fired = false
        fdBrakeState.firstShotTime = nil
        fdBrakeState.brakeUntil = 0
        fdBrakeState.stuckSince = nil
        fdBrakeState.outStuckSince = nil
        fdBrakeState.arrivedAt = nil
        fdBrakeState.nextOutCheck = 0
        fdBrakeState.lostTargetCount = 0
        fdBrakeState.targetName = ""
        fdBrakeState.targetPlr = nil
        fdBrakeState.targetOrigPos = nil
        fdBrakeState.hitPoint = nil
        fdBrakeState.isPredTarget = false
        fdBrakeState.scanJob = nil
        fdBrakeState.outCharFilter = nil
        fdBrakeState.retreatStart = 0
        fdBrakeState.teleported = false
        fdBrakeState.nextScan = now + 0.05
        updateKeysDown()
    end

    local function doRaycast(arg1, arg2)
        rayParams.FilterDescendantsInstances = arg2 and { arg2 } or {}
        local raycast = workspaceService:Raycast(arg1 + Vector3.new(0, 1.5, 0), Vector3.new(0, -8, 0), rayParams)
        return raycast and raycast.Position.Y or (arg1.Y - 2.5)
    end

    local function doGetPlayerHitboxPosition(getLocalPlayerRes, arg2, arg3)
        local raycastRes = doRaycast(arg2, arg3)
        if not fdBrakeState.floorY then
            fdBrakeState.floorY = raycastRes
        end
        local playerHitboxPosition = entity.get_player_hitbox_position(getLocalPlayerRes, "head")
        fdBrakeState.eyeOffset = (playerHitboxPosition and (playerHitboxPosition - arg2).Magnitude <= 6.5) and (playerHitboxPosition - arg2) or Vector3.new(0, (raycastRes + 4.5) - arg2.Y, 0)
        fdBrakeState.eyeHeight = math.clamp((arg2.Y + fdBrakeState.eyeOffset.Y) - raycastRes, 2.2, 5.5)
    end

    local function doGetPlayers(arg1)
        local tbl2 = {}
        if arg1 then
            tbl2[1] = arg1
        end
        for _, item in ipairs(playersService:GetPlayers()) do
            if item.Character and item.Character ~= arg1 then
                tbl2[#tbl2 + 1] = item.Character
            end
        end
        return tbl2
    end

    local function checkRaycast(vec3, calcVal, arg3)
        rayParams.FilterDescendantsInstances = arg3
        local floorY = fdBrakeState.floorY or vec3.Y
        local newRes = doNew(calcVal - vec3)
        if newRes.Magnitude > 0.2 then
            local raycast = workspaceService:Raycast(Vector3.new(vec3.X, floorY + 2.5, vec3.Z), newRes, rayParams)
            if raycast then
                return false, nil, true
            end
        end
        local raycast2 = workspaceService:Raycast(Vector3.new(calcVal.X, floorY + 3.0, calcVal.Z), Vector3.new(0, -7.0, 0), rayParams)
        if not raycast2 then
            return false, nil, false
        end
        if math.abs(raycast2.Position.Y - floorY) > 3.5 then
            return false, nil, false
        end
        return true, raycast2.Position.Y, false
    end

    local function doNew2(playerHitboxPosition, playerVelocity, num, cond)
        if typeof(playerVelocity) ~= "Vector3" or num <= 0 then
            return Vector3.zero
        end
        local newRes = doNew(playerVelocity)
        if newRes.Magnitude < 3.5 and math.abs(playerVelocity.Y) < 4.0 then
            return Vector3.zero
        end
        local yCalcCalc = (math.abs(playerVelocity.Y) >= 4.0) and (playerVelocity.Y * num - 0.5 * 23.0 * num * num) or 0
        local vec3 = Vector3.new(newRes.X * num, math.clamp(yCalcCalc, -5.0, 5.0), newRes.Z * num)
        if vec3.Magnitude < 0.1 then
            return Vector3.zero
        end
        if vec3.Magnitude > 7.5 then
            vec3 = vec3.Unit * 7.5
        end
        if cond then
            rayParams.FilterDescendantsInstances = cond
            local raycast = workspaceService:Raycast(playerHitboxPosition, vec3, rayParams)
            if raycast then
                local maxVal = math.max(0, (raycast.Position - playerHitboxPosition).Magnitude - 0.85)
                vec3 = vec3.Unit * maxVal
            end
        end
        return vec3
    end

    local function doGetEnemies(arg1, arg2, arg3, getPlayersRes)
        local tbl2 = {}
        local enemies = entity and entity.get_enemies and entity.get_enemies()
        if type(enemies) ~= "table" then
            return tbl2
        end
        local num = 0
        if predictMoveCtrl:get() then
            local latency = (client and client.latency and client.latency()) or 0.04
            num = math.clamp(latency * 0.5 + 0.14, 0.08, 0.28)
        end
        local pos = arg3 and arg3.CFrame.Position or arg2
        local lookVec = arg3 and arg3.CFrame.LookVector or Vector3.new(0, 0, -1)
        local getPlayerInfo = entity and (entity.get_player_info or entity.get_info)
        for _, enemy in ipairs(enemies) do
            if enemy ~= arg1 and entity.is_alive(enemy) then
                local playerHitboxPosition = entity.get_player_hitbox_position(enemy, "head")
                if playerHitboxPosition then
                    local magnitude = (playerHitboxPosition - arg2).Magnitude
                    if magnitude > 1 and magnitude <= 260 then
                        local playerVelocity = (entity.get_player_velocity and entity.get_player_velocity(enemy)) or Vector3.zero
                        local playerHitboxPosition2 = entity.get_player_hitbox_position(enemy, "chest")
                        local playerHitboxPosition3 = entity.get_player_hitbox_position(enemy, "pelvis")
                        local playerName = (entity.get_player_name and entity.get_player_name(enemy)) or "Enemy"
                        local char = nil
                        if type(getPlayerInfo) == "function" then
                            local ok, res = pcall(getPlayerInfo, enemy)
                            if ok and type(res) == "table" then
                                char = res.character or res.model
                            end
                        end
                        if not char and playerName ~= "" then
                            local childInst = playersService:FindFirstChild(playerName)
                            if childInst and childInst.Character then
                                char = childInst.Character
                            end
                        end
                        local playerHitboxPositionCopyCalc = playerHitboxPosition - pos
                        local dot = playerHitboxPositionCopyCalc:Dot(lookVec)
                        local magnitude2 = (playerHitboxPositionCopyCalc - lookVec * math.max(0, dot)).Magnitude
                        if dot < 0 then
                            magnitude2 = magnitude2 + 200
                        end
                        local playerHealth = (entity.get_player_health and entity.get_player_health(enemy)) or 100
                        tbl2[#tbl2 + 1] = {
                            plr = enemy,
                            char = char,
                            dist = magnitude,
                            rayDist = magnitude2,
                            hp = helperFn(playerHealth) and playerHealth or 100,
                            vel = playerVelocity,
                            rawHead = playerHitboxPosition,
                            head = playerHitboxPosition,
                            rawChest = playerHitboxPosition2,
                            chest = playerHitboxPosition2,
                            predChest = nil,
                            pelvis = playerHitboxPosition3,
                            isMoving = false,
                            shift = Vector3.zero,
                            name = playerName,
                        }
                    end
                end
            end
        end
        table.sort(tbl2, function(arg12, arg22) return arg12.rayDist < arg22.rayDist end)
        if num > 0 and #tbl2 > 0 then
            local cond = getPlayersRes or doGetPlayers(localPlayer and localPlayer.Character)
            for i = 1, math.min(3, #tbl2) do
                local tbl2Item = tbl2[i]
                local new2Res = doNew2(tbl2Item.rawHead, tbl2Item.vel, num, cond)
                tbl2Item.shift = new2Res
                tbl2Item.isMoving = new2Res.Magnitude > 0.55
                tbl2Item.head = tbl2Item.rawHead + new2Res
                tbl2Item.predChest = tbl2Item.rawChest and (tbl2Item.rawChest + new2Res) or nil
            end
        end
        return tbl2
    end

    local function checkRaycast2(arg1, listItem)
        local calcVal = listItem - arg1
        if calcVal.Magnitude < 0.05 then
            return true
        end
        return workspaceService:Raycast(arg1, calcVal, rayParams2) == nil
    end

    local function doNew3(vec3, list3)
        local minDmgVal = minDmgCtrl:get()
        local headOnlyVal = headOnlyCtrl:get()
        local predictMoveVal = predictMoveCtrl:get()
        local num, val, val2, isEnabled = 0, nil, nil, false
        for i = 1, math.min(2, #list3) do
            local entry = list3[i]
            local num2, rawHead, isEnabled2 = 0, entry.rawHead, false
            local newRes = doNew(entry.rawHead - vec3)
            local unitDir = newRes.Magnitude > 0.01 and Vector3.new(-newRes.Z, 0, newRes.X).Unit or Vector3.new(1, 0, 0)
            if checkRaycast2(vec3, entry.rawHead) then
                num2, rawHead = 100, entry.rawHead
            else
                local list = {
                    entry.rawHead + Vector3.new(0, 0.58, 0),
                    entry.rawHead + unitDir * 0.55,
                    entry.rawHead - unitDir * 0.55,
                }
                for _, listItem in ipairs(list) do
                    if checkRaycast2(vec3, listItem) then
                        num2, rawHead = 100, listItem
                        break
                    end
                end
                if num2 < minDmgVal and predictMoveVal and entry.isMoving then
                    if checkRaycast2(vec3, entry.head) then
                        num2, rawHead, isEnabled2 = 100, entry.head, true
                    elseif checkRaycast2(vec3, entry.head + Vector3.new(0, 0.50, 0)) then
                        num2, rawHead, isEnabled2 = 100, entry.head + Vector3.new(0, 0.50, 0), true
                    end
                end
            end
            local cond = entry.hp <= 78
            if (not headOnlyVal or cond) and num2 < minDmgVal and not (num2 > 0 and num2 >= entry.hp) then
                local maxVal = cond and math.max(entry.hp + 25, 95) or 60
                if entry.chest and checkRaycast2(vec3, entry.chest) then
                    num2, rawHead, isEnabled2 = math.max(num2, maxVal), entry.chest, false
                elseif entry.pelvis and checkRaycast2(vec3, entry.pelvis) then
                    num2, rawHead, isEnabled2 = math.max(num2, maxVal), entry.pelvis, false
                elseif predictMoveVal and entry.isMoving and entry.predChest and checkRaycast2(vec3, entry.predChest) then
                    num2, rawHead, isEnabled2 = math.max(num2, maxVal), entry.predChest, true
                end
            end
            if (num2 >= minDmgVal or (num2 > 0 and num2 >= entry.hp)) and num2 > num then
                num = num2
                val = entry
                val2 = rawHead
                isEnabled = isEnabled2
            end
        end
        return num, val, val2, isEnabled
    end

    local function doGetDamage(vec3, entry4)
        if not entry4 or not wallbangPeekCtrl:get() or not rage or type(rage.get_damage) ~= "function" then
            return 0, nil
        end
        local minDmgVal = minDmgCtrl:get()
        local headOnlyVal = headOnlyCtrl:get()
        local num, rawHead = 0, entry4.rawHead
        local ok, res = pcall(rage.get_damage, vec3, entry4.plr, "head")
        if ok and helperFn(res) and res > num then
            num, rawHead = res, entry4.rawHead
        end
        if (not headOnlyVal or entry4.hp <= 78) and num < minDmgVal and not (num > 0 and num >= entry4.hp) then
            local ok2, result = pcall(rage.get_damage, vec3, entry4.plr, "chest")
            if ok2 and helperFn(result) and result > num then
                num, rawHead = result, entry4.chest or entry4.rawHead
            end
        end
        return num, rawHead
    end

    local function doNew4(arg1, entry2, calcVal2, entry, entry3Item, entry4, arg7, arg8, scanJob, arg10)
        local calcVal2Copy, entryCopy, entry3ItemCopy, arg8Copy = calcVal2, entry, entry3Item, arg8
        local maxD = scanJob.maxD
        local step = scanJob.step
        local minDmg = scanJob.minDmg
        if not arg10 and edgeRefineCtrl:get() and entry > 0.75 then
            local cond = entry <= 1.01 and 0.25 or math.max(0.4, entry - step)
            local condCopy, entryCopy2 = cond, entry
            for _ = 1, 2 do
                local condCopyCopyCalcCalc = (condCopy + entryCopy2) * 0.5
                local calcVal = arg1 + entry2 * condCopyCopyCalcCalc
                local raycastRes, val = checkRaycast(arg1, calcVal, scanJob.charFilter)
                if raycastRes then
                    local new3Res, val2, val3, val4 = doNew3(Vector3.new(calcVal.X, val + fdBrakeState.eyeHeight, calcVal.Z), scanJob.enemies)
                    if val2 and (new3Res >= minDmg or (new3Res > 0 and new3Res >= val2.hp)) then
                        entryCopy2 = condCopyCopyCalcCalc
                        calcVal2Copy = calcVal
                        entryCopy = condCopyCopyCalcCalc
                        entry3ItemCopy = val
                        arg7 = val3 or arg7
                        arg8Copy = val4
                    else
                        condCopy = condCopyCopyCalcCalc
                    end
                else
                    condCopy = condCopyCopyCalcCalc
                end
            end
        end
        local minVal = math.min(maxD, entryCopy + 0.55)
        if minVal > entryCopy + 0.05 then
            local calcVal = arg1 + entry2 * minVal
            local raycastRes, val = checkRaycast(arg1, calcVal, scanJob.charFilter)
            if raycastRes then
                local vec3 = Vector3.new(calcVal.X, val + fdBrakeState.eyeHeight, calcVal.Z)
                if arg10 then
                    local getDamageRes, val2 = doGetDamage(vec3, entry4)
                    if getDamageRes >= minDmg or (getDamageRes > 0 and getDamageRes >= entry4.hp) then
                        calcVal2Copy = calcVal
                        entry3ItemCopy = val
                        arg7 = val2 or arg7
                    end
                else
                    local new3Res, val2, val3, val4 = doNew3(vec3, scanJob.enemies)
                    if val2 and (new3Res >= minDmg or (new3Res > 0 and new3Res >= val2.hp)) then
                        calcVal2Copy = calcVal
                        entry3ItemCopy = val
                        arg7 = val3 or arg7
                        arg8Copy = val4
                    end
                end
            end
        end
        return calcVal2Copy, entry4, arg7, entry3ItemCopy + fdBrakeState.eyeHeight, arg8Copy
    end

    local function doNew5(getLocalPlayerRes, arg2, arg3, camera, now)
        local scanJob = fdBrakeState.scanJob
        if not scanJob or (now - scanJob.startedAt) >= 0.14 or scanJob.done then
            if scanJob and scanJob.done and now < scanJob.restartAt then
                return nil
            end
            local getPlayersRes = doGetPlayers(arg2)
            local getEnemiesRes = doGetEnemies(getLocalPlayerRes, arg3, camera, getPlayersRes)
            if #getEnemiesRes == 0 then
                fdBrakeState.scanJob = nil
                return nil
            end
            local newRes = doNew(camera.CFrame.RightVector)
            if newRes.Magnitude < 0.01 then
                return nil
            end
            newRes = newRes.Unit
            local vec3 = Vector3.new(-newRes.Z, 0, newRes.X)
            local list = radialScanCtrl:get() and {
                newRes,
                -newRes,
                (newRes + vec3).Unit,
                (-newRes + vec3).Unit,
                (newRes - vec3).Unit,
                (-newRes - vec3).Unit,
                vec3,
                -vec3,
            } or { newRes, -newRes }
            local distanceVal = distanceCtrl:get()
            local maxVal = math.max(1, stepCtrl:get())
            local tbl2 = {}
            if maxVal > 1 and distanceVal >= 1 then
                tbl2[#tbl2 + 1] = 1.0
            end
            for i = maxVal, distanceVal, maxVal do
                tbl2[#tbl2 + 1] = i
            end
            if #tbl2 == 0 or tbl2[#tbl2] < distanceVal - 0.25 then
                tbl2[#tbl2 + 1] = distanceVal
            end
            scanJob = {
                enemies = getEnemiesRes,
                charFilter = getPlayersRes,
                dirs = list,
                dists = tbl2,
                blockedDir = {},
                standCache = {},
                maxD = distanceVal,
                step = maxVal,
                minDmg = minDmgCtrl:get(),
                dIdx = 1,
                dirIdx = 1,
                pass = 1,
                startedAt = now,
                done = false,
                restartAt = 0,
            }
            fdBrakeState.scanJob = scanJob
        end
        rayParams2.FilterDescendantsInstances = scanJob.charFilter
        local cond = wallbangPeekCtrl:get() and rage and type(rage.get_damage) == "function"
        local clockTime = os.clock()
        local num, num2 = 0, 0
        while not scanJob.done and num < 12 and (os.clock() - clockTime) < 0.0012 do
            if scanJob.pass == 2 and num2 >= 2 then
                break
            end
            local dIdx, dirIdx = scanJob.dIdx, scanJob.dirIdx
            local entry = scanJob.dists[dIdx]
            local entry2 = scanJob.dirs[dirIdx]
            scanJob.dirIdx = dirIdx + 1
            if scanJob.dirIdx > #scanJob.dirs then
                scanJob.dirIdx = 1
                scanJob.dIdx = dIdx + 1
                if scanJob.dIdx > #scanJob.dists then
                    if scanJob.pass == 1 and cond and scanJob.enemies[1] then
                        scanJob.pass = 2
                        scanJob.dIdx = (scanJob.dists[1] == 1.0 and #scanJob.dists > 1) and 2 or 1
                        scanJob.dirIdx = 1
                    else
                        scanJob.done = true
                        scanJob.restartAt = now + 0.025
                    end
                end
            end
            if not scanJob.blockedDir[dirIdx] then
                local dIdxCopyCalcCalc = dIdx * 16 + dirIdx
                local entry3 = scanJob.standCache[dIdxCopyCalcCalc]
                local raycastRes, entry3Item, calcVal
                if entry3 == nil then
                    calcVal = arg3 + entry2 * entry
                    local val
                    raycastRes, entry3Item, val = checkRaycast(arg3, calcVal, scanJob.charFilter)
                    if val then
                        scanJob.blockedDir[dirIdx] = true
                        scanJob.standCache[dIdxCopyCalcCalc] = false
                    elseif raycastRes then
                        scanJob.standCache[dIdxCopyCalcCalc] = { calcVal, entry3Item }
                    else
                        scanJob.standCache[dIdxCopyCalcCalc] = false
                    end
                elseif entry3 then
                    raycastRes, calcVal, entry3Item = true, entry3[1], entry3[2]
                end
                if raycastRes then
                    num = num + 1
                    local vec3 = Vector3.new(calcVal.X, entry3Item + fdBrakeState.eyeHeight, calcVal.Z)
                    if scanJob.pass == 1 then
                        local new3Res, val, val2, val3 = doNew3(vec3, scanJob.enemies)
                        if val then
                            fdBrakeState.scanJob = nil
                            return doNew4(arg3, entry2, calcVal, entry, entry3Item, val, val2, val3, scanJob, false)
                        end
                    elseif scanJob.pass == 2 and (entry >= 2 or dIdx == #scanJob.dists) then
                        local entry4 = scanJob.enemies[1]
                        if entry4 then
                            num2 = num2 + 1
                            local getDamageRes, val = doGetDamage(vec3, entry4)
                            if getDamageRes >= scanJob.minDmg or (getDamageRes > 0 and getDamageRes >= entry4.hp) then
                                fdBrakeState.scanJob = nil
                                return doNew4(arg3, entry2, calcVal, entry, entry3Item, entry4, val, false, scanJob, true)
                            end
                        end
                    end
                end
            end
        end
        return nil
    end

    local function checkDot(camera, arg2, arg3, arg4, now, arg6, arg7)
        local newRes = doNew(arg4 - arg2)
        local magnitude = newRes.Magnitude
        local newRes2 = doNew(camera.CFrame.RightVector)
        local newRes3 = doNew(camera.CFrame.LookVector)
        if newRes2.Magnitude < 0.01 or newRes3.Magnitude < 0.01 then
            updateKeysDown()
            return true
        end
        newRes2, newRes3 = newRes2.Unit, newRes3.Unit
        local newRes4 = doNew(arg3)
        local magnitude2 = newRes4.Magnitude
        local cond = arg6 or (arg7 and 0.35 or 0.55)
        if magnitude <= cond then
            if arg7 then
                if magnitude2 > 2.4 then
                    local unitDir = newRes4.Unit
                    local dot, dot2 = unitDir:Dot(newRes2), unitDir:Dot(newRes3)
                    local tbl2 = {}
                    if math.abs(dot2) > 0.30 * math.abs(dot) then
                        tbl2[dot2 > 0 and "S" or "W"] = true
                    end
                    if math.abs(dot) > 0.30 * math.abs(dot2) then
                        tbl2[dot > 0 and "A" or "D"] = true
                    end
                    updateKeysDown2(tbl2)
                    return false
                end
                updateKeysDown()
                return true
            end
            if counterStrafeCtrl:get() and magnitude2 > 3.2 and fdBrakeState.brakeUntil == 0 then
                fdBrakeState.brakeUntil = now + 0.06
            end
            if now < fdBrakeState.brakeUntil then
                if magnitude2 > 0.5 then
                    local unitDir = newRes4.Unit
                    local dot, dot2 = unitDir:Dot(newRes2), unitDir:Dot(newRes3)
                    local tbl2 = {}
                    if math.abs(dot2) > 0.45 * math.abs(dot) then
                        tbl2[dot2 > 0 and "S" or "W"] = true
                    end
                    if math.abs(dot) > 0.45 * math.abs(dot2) then
                        tbl2[dot > 0 and "A" or "D"] = true
                    end
                    updateKeysDown2(tbl2)
                    return false
                end
            end
            updateKeysDown()
            return true
        end
        fdBrakeState.brakeUntil = 0
        if arg7 and magnitude < 1.2 and magnitude2 > 10.5 then
            local unitDir = newRes4.Unit
            local dot, dot2 = unitDir:Dot(newRes2), unitDir:Dot(newRes3)
            local tbl2 = {}
            if math.abs(dot2) > 0.35 * math.abs(dot) then
                tbl2[dot2 > 0 and "S" or "W"] = true
            end
            if math.abs(dot) > 0.35 * math.abs(dot2) then
                tbl2[dot > 0 and "A" or "D"] = true
            end
            updateKeysDown2(tbl2)
            return false
        end
        local unitDir2 = newRes.Unit
        local dot3, dot4 = unitDir2:Dot(newRes2), unitDir2:Dot(newRes3)
        local cond2 = (arg7 and magnitude < 2.2) and 0.22 or 0.35
        local tbl3 = {}
        if math.abs(dot4) > cond2 * math.abs(dot3) then
            tbl3[dot4 > 0 and "W" or "S"] = true
        end
        if math.abs(dot3) > cond2 * math.abs(dot4) then
            tbl3[dot3 > 0 and "D" or "A"] = true
        end
        updateKeysDown2(tbl3)
        return false
    end
    local list2 = {
        { 1, 2 },
        { 2, 3 },
        { 3, 4 },
        { 4, 1 },
        { 5, 6 },
        { 6, 7 },
        { 7, 8 },
        { 8, 5 },
        { 1, 5 },
        { 2, 6 },
        { 3, 7 },
        { 4, 8 },
    }

    local function resetVisShown()
        if not fdBrakeState.visShown then
            return
        end
        fdBrakeState.visShown = false
        for i = 1, 16 do
            ringTbl.ring[i].Visible = false
            ringTbl.rangeRing[i].Visible = false
        end
        for i = 1, 12 do
            ringTbl.box[i].Visible = false
        end
        ringTbl.line.Visible = false
        ringTbl.dot.Visible = false
        ringTbl.shotLine.Visible = false
        ringTbl.shotDot.Visible = false
        ringTbl.label.Visible = false
    end

    local function drawFromRgb(arg1)
        if not showRangeCtrl:get() or not fdBrakeState.origin or not arg1 or not render or type(render.world_to_screen) ~= "function" then
            resetVisShown()
            return
        end
        fdBrakeState.visShown = true
        local chimeraPeekColorVal = (chimeraPeekColorColor and chimeraPeekColorColor:get()) or Color3.fromRGB(174, 92, 255)
        local floorYCalc = (fdBrakeState.floorY or (fdBrakeState.origin.Y - 2.5)) + 0.08
        local vec3 = Vector3.new(fdBrakeState.origin.X, floorYCalc, fdBrakeState.origin.Z)
        local num = 1.6
        local distanceVal = distanceCtrl:get()
        local tbl2, tbl3 = {}, {}
        for i = 1, 16 do
            local tblItem = tbl[i]
            local tblItemItem, tblItemItem2 = tblItem[1], tblItem[2]
            local worldToScreen, onScreen, val = render.world_to_screen(vec3 + Vector3.new(tblItemItem * num, 0, tblItemItem2 * num))
            tbl2[i] = val and vector(worldToScreen, onScreen) or nil
            local worldToScreen2, onScreen2, val2 = render.world_to_screen(vec3 + Vector3.new(tblItemItem * distanceVal, 0, tblItemItem2 * distanceVal))
            tbl3[i] = val2 and vector(worldToScreen2, onScreen2) or nil
        end
        for i = 1, 16 do
            local iCopyCalcCalc = (i % 16) + 1
            local tbl2Item, tbl2Item2 = tbl2[i], tbl2[iCopyCalcCalc]
            if tbl2Item and tbl2Item2 then
                ringTbl.ring[i].From = tbl2Item
                ringTbl.ring[i].To = tbl2Item2
                ringTbl.ring[i].Color = chimeraPeekColorVal
                ringTbl.ring[i].Visible = true
            else
                ringTbl.ring[i].Visible = false
            end
            local tbl3Item, tbl3Item2 = tbl3[i], tbl3[iCopyCalcCalc]
            if tbl3Item and tbl3Item2 then
                ringTbl.rangeRing[i].From = tbl3Item
                ringTbl.rangeRing[i].To = tbl3Item2
                ringTbl.rangeRing[i].Color = chimeraPeekColorVal
                ringTbl.rangeRing[i].Visible = true
            else
                ringTbl.rangeRing[i].Visible = false
            end
        end
        local worldToScreen3, onScreen3, val3 = render.world_to_screen(vec3)
        if val3 and fdBrakeState.dest then
            local worldToScreen, onScreen, val = render.world_to_screen(Vector3.new(fdBrakeState.dest.X, floorYCalc, fdBrakeState.dest.Z))
            if val then
                ringTbl.line.From = vector(worldToScreen3, onScreen3)
                ringTbl.line.To = vector(worldToScreen, onScreen)
                ringTbl.line.Color = chimeraPeekColorVal
                ringTbl.line.Visible = true
                ringTbl.dot.Position = vector(worldToScreen, onScreen)
                ringTbl.dot.Color = chimeraPeekColorVal
                ringTbl.dot.Visible = true
            else
                ringTbl.line.Visible = false
                ringTbl.dot.Visible = false
            end
        else
            ringTbl.line.Visible = false
            ringTbl.dot.Visible = false
        end
        if fdBrakeState.dest then
            local x, floorYCalcCopy, z = fdBrakeState.dest.X, floorYCalc, fdBrakeState.dest.Z
            local num2, num3 = 1.3, 5.2
            local list = {
                Vector3.new(x - num2, floorYCalcCopy, z - num2),
                Vector3.new(x + num2, floorYCalcCopy, z - num2),
                Vector3.new(x + num2, floorYCalcCopy, z + num2),
                Vector3.new(x - num2, floorYCalcCopy, z + num2),
                Vector3.new(x - num2, floorYCalcCopy + num3, z - num2),
                Vector3.new(x + num2, floorYCalcCopy + num3, z - num2),
                Vector3.new(x + num2, floorYCalcCopy + num3, z + num2),
                Vector3.new(x - num2, floorYCalcCopy + num3, z + num2),
            }
            local tbl4 = {}
            for i = 1, 8 do
                local worldToScreen, onScreen, val = render.world_to_screen(list[i])
                tbl4[i] = val and vector(worldToScreen, onScreen) or nil
            end
            for i = 1, 12 do
                local list2Item = list2[i]
                local tbl4Item, tbl4Item2 = tbl4[list2Item[1]], tbl4[list2Item[2]]
                if tbl4Item and tbl4Item2 then
                    ringTbl.box[i].From = tbl4Item
                    ringTbl.box[i].To = tbl4Item2
                    ringTbl.box[i].Color = chimeraPeekColorVal
                    ringTbl.box[i].Visible = true
                else
                    ringTbl.box[i].Visible = false
                end
            end
        else
            for i = 1, 12 do
                ringTbl.box[i].Visible = false
            end
        end
        if fdBrakeState.dest and fdBrakeState.hitPoint then
            local worldToScreen, onScreen, val = render.world_to_screen(Vector3.new(fdBrakeState.dest.X, fdBrakeState.destEyeY or (fdBrakeState.dest.Y + fdBrakeState.eyeOffset.Y), fdBrakeState.dest.Z))
            local worldToScreen2, onScreen2, val2 = render.world_to_screen(fdBrakeState.hitPoint)
            if val and val2 then
                local col = fdBrakeState.isPredTarget and Color3.fromRGB(221, 175, 255) or chimeraPeekColorVal
                ringTbl.shotLine.From = vector(worldToScreen, onScreen)
                ringTbl.shotLine.To = vector(worldToScreen2, onScreen2)
                ringTbl.shotLine.Color = col
                ringTbl.shotLine.Visible = true
                ringTbl.shotDot.Position = vector(worldToScreen2, onScreen2)
                ringTbl.shotDot.Color = col
                ringTbl.shotDot.Visible = true
            else
                ringTbl.shotLine.Visible = false
                ringTbl.shotDot.Visible = false
            end
        else
            ringTbl.shotLine.Visible = false
            ringTbl.shotDot.Visible = false
        end
        if val3 then
            ringTbl.label.Position = vector(worldToScreen3, onScreen3 - 18)
            ringTbl.label.Text = string.format("AI PEEK [%s | %dst]%s%s", fdBrakeState.waitReason or string.upper(fdBrakeState.phase), distanceVal, fdBrakeState.targetName ~= "" and (" -> " .. fdBrakeState.targetName) or "", fdBrakeState.isPredTarget and " [PRED]" or "")
            ringTbl.label.Visible = true
        else
            ringTbl.label.Visible = false
        end
    end

    local function doGetActive()
        if not weapon or type(weapon.get_active) ~= "function" then
            return nil, false, 0.25, 0.30, false
        end
        local ok, res = pcall(weapon.get_active)
        if not ok or type(res) ~= "table" then
            return nil, true, 0.25, 0.30, false
        end
        local strVal = tostring(res.id or res.name or "")
        local lowerStr = string.lower(strVal .. " " .. tostring(res.name or "") .. " " .. tostring(res.type or res.category or ""))
        if strVal == "" or string.find(lowerStr, "knife", 1, true) or string.find(lowerStr, "melee", 1, true) or string.find(lowerStr, "grenade", 1, true) or string.find(lowerStr, "molotov", 1, true) or string.find(lowerStr, "smoke", 1, true) or string.find(lowerStr, "flash", 1, true) or string.find(lowerStr, "decoy", 1, true) or string.find(lowerStr, "hegrenade", 1, true) or string.find(lowerStr, "c4", 1, true) or string.find(lowerStr, "bomb", 1, true) then
            return strVal, true, 0.25, 0.30, false
        end
        local num, isEnabled = 0, false
        if type(weapon.get_info) == "function" then
            local ok2, result = pcall(weapon.get_info, res.id or res.name)
            if ok2 and type(result) == "table" then
                if type(result.fire_rate) == "number" and result.fire_rate > 0 then
                    num = result.fire_rate
                end
                isEnabled = result.can_double_tap == true
            end
        end
        local matchRes = string.find(lowerStr, "scout", 1, true) or string.find(lowerStr, "ssg", 1, true)
        local matchRes2 = string.find(lowerStr, "awp", 1, true)
        local numCopy = matchRes and (num > 0.2 and num or 1.25) or (matchRes2 and (num > 0.2 and num or 1.45) or (num > 0.05 and num or 0.25))
        local cond = matchRes and 0.85 or (matchRes2 and 0.90 or 0.30)
        return strVal, false, numCopy, cond, isEnabled
    end

    local function doIsDtActive(arg1)
        local _, val, val2, _, val3 = doGetActive()
        if val then
            return
        end
        local isDtCharged = val3 and rage and type(rage.is_dt_active) == "function" and rage.is_dt_active() and type(rage.is_dt_charged) == "function" and rage.is_dt_charged()
        local cond = isDtCharged and 0.08 or val2
        fdBrakeState.wepTrack.nextFireAt = math.max(fdBrakeState.wepTrack.nextFireAt or 0, arg1 + cond)
    end

    local function checkGetAmmo(now)
        local getActiveRes, val, val2, val3 = doGetActive()
        local val4 = nil
        if weapon and type(weapon.get_ammo) == "function" then
            local ok, res = pcall(weapon.get_ammo)
            if ok and type(res) == "number" then
                val4 = res
            end
        end
        local isEnabled = false
        if weapon and type(weapon.is_reloading) == "function" then
            local ok, res = pcall(weapon.is_reloading)
            if ok and res == true then
                isEnabled = true
            end
        end
        local wepTrack = fdBrakeState.wepTrack
        if getActiveRes ~= wepTrack.id then
            wepTrack.id = getActiveRes
            wepTrack.ammo = val4
            if not val and getActiveRes ~= nil and getActiveRes ~= "" then
                wepTrack.nextFireAt = math.max(wepTrack.nextFireAt or 0, now + val3)
            end
        elseif type(val4) == "number" and type(wepTrack.ammo) == "number" and val4 < wepTrack.ammo and not isEnabled then
            doIsDtActive(now)
        end
        wepTrack.ammo = val4
        if val then
            return false, "NO GUN"
        end
        if isEnabled then
            return false, "RELOAD"
        end
        if type(val4) == "number" and val4 <= 0 then
            return false, "NO AMMO"
        end
        local cond = (val2 >= 0.8) and 0.12 or 0.05
        if now < (wepTrack.nextFireAt or 0) - cond then
            local maxVal = math.max(0.1, (wepTrack.nextFireAt or 0) - now)
            local boltStr = (val2 >= 0.8) and "BOLT" or "CD"
            return false, string.format("%s %.1fs", boltStr, maxVal)
        end
        return true, nil
    end

    local function doIsActive()
        if fdBrakeState.cleaned then
            return
        end
        local getLocalPlayerRes, val, val2, val3 = doGetLocalPlayer()
        local camera = workspaceService.CurrentCamera
        if not enabledCtrl:get() or not getLocalPlayerRes or not camera then
            if fdBrakeState.phase ~= "idle" then
                updatePhase()
            end
            resetVisShown()
            return
        end
        local cond = (peekBindBind:get() == true) or (peekBindBind.is_active and peekBindBind:is_active() == true)
        local isNot = cond and not fdBrakeState.wasHeld
        fdBrakeState.wasHeld = cond
        local now = globals.realtime()
        local getAmmoRes, val4 = checkGetAmmo(now)
        if isNot and fdBrakeState.phase == "idle" then
            fdBrakeState.floorY = nil
            doGetPlayerHitboxPosition(getLocalPlayerRes, val2, val)
            fdBrakeState.origin = val2
            fdBrakeState.phase = "scan"
            fdBrakeState.nextScan = 0
            fdBrakeState.fired = false
            fdBrakeState.firstShotTime = nil
            fdBrakeState.stuckSince = nil
            fdBrakeState.outStuckSince = nil
            fdBrakeState.arrivedAt = nil
            fdBrakeState.nextOutCheck = 0
            fdBrakeState.lostTargetCount = 0
            fdBrakeState.waitReason = nil
        end
        sharedState.aiPeekActive = fdBrakeState.phase ~= "idle"
        sharedState.aiPeekPhase = fdBrakeState.phase
        if fdBrakeState.phase == "scan" then
            if not cond then
                updatePhase()
                resetVisShown()
                return
            end
            if not getAmmoRes then
                fdBrakeState.waitReason = val4
                fdBrakeState.dest = nil
                fdBrakeState.hitPoint = nil
            else
                fdBrakeState.waitReason = nil
                doGetPlayerHitboxPosition(getLocalPlayerRes, val2, val)
                local new5Res, val5, val6, val7, val8 = doNew5(getLocalPlayerRes, val, fdBrakeState.origin, camera, now)
                if new5Res and val5 then
                    fdBrakeState.dest = new5Res
                    fdBrakeState.destEyeY = val7
                    fdBrakeState.targetPlr = val5.plr
                    fdBrakeState.targetName = val5.name or ""
                    fdBrakeState.targetOrigPos = val5.rawHead
                    fdBrakeState.hitPoint = val6
                    fdBrakeState.isPredTarget = val8 == true
                    fdBrakeState.outCharFilter = doGetPlayers(val)
                    fdBrakeState.phase = "out"
                    fdBrakeState.deadline = now + math.max(0.85, (new5Res - val2).Magnitude / 12 + 0.4)
                    fdBrakeState.nextOutCheck = now + 0.04
                    fdBrakeState.lostTargetCount = 0
                    fdBrakeState.stuckSince = nil
                    fdBrakeState.outStuckSince = nil
                    fdBrakeState.arrivedAt = nil
                    checkDot(camera, val2, val3, fdBrakeState.dest, now, 0.55)
                end
            end
        elseif fdBrakeState.phase == "out" then
            fdBrakeState.waitReason = nil
            if fdBrakeState.firstShotTime and not fdBrakeState.fired and (now - fdBrakeState.firstShotTime) >= 0.11 then
                fdBrakeState.fired = true
            end
            local cond2 = (not getAmmoRes) and (val4 == "RELOAD" or val4 == "NO AMMO" or val4 == "NO GUN")
            if fdBrakeState.targetPlr then
                if not entity.is_alive(fdBrakeState.targetPlr) then
                    cond2 = true
                elseif fdBrakeState.targetOrigPos then
                    local playerHitboxPosition = entity.get_player_hitbox_position(fdBrakeState.targetPlr, "head")
                    if not playerHitboxPosition or (playerHitboxPosition - fdBrakeState.targetOrigPos).Magnitude > 10 then
                        cond2 = true
                    end
                end
            end
            if cond and not fdBrakeState.fired and not cond2 and fdBrakeState.targetPlr and now >= fdBrakeState.nextOutCheck then
                fdBrakeState.nextOutCheck = now + 0.04
                local playerHitboxPosition = entity.get_player_hitbox_position(fdBrakeState.targetPlr, "head")
                if not playerHitboxPosition then
                    fdBrakeState.lostTargetCount = fdBrakeState.lostTargetCount + 1
                else
                    local playerHitboxPosition2 = entity.get_player_hitbox_position(fdBrakeState.targetPlr, "chest")
                    local playerHitboxPosition3 = entity.get_player_hitbox_position(fdBrakeState.targetPlr, "pelvis")
                    local playerVelocity = (entity.get_player_velocity and entity.get_player_velocity(fdBrakeState.targetPlr)) or Vector3.zero
                    local playerHealth = (entity.get_player_health and entity.get_player_health(fdBrakeState.targetPlr)) or 100
                    local char = nil
                    if fdBrakeState.targetName ~= "" then
                        local childInst = playersService:FindFirstChild(fdBrakeState.targetName)
                        if childInst and childInst.Character then
                            char = childInst.Character
                        end
                    end
                    local magnitude = doNew(fdBrakeState.dest - val2).Magnitude
                    local latency = (client and client.latency and client.latency()) or 0.04
                    local clampedVal = predictMoveCtrl:get() and math.clamp(magnitude / 20 + latency * 0.5 + 0.03, 0.05, 0.24) or 0
                    local outCharFilter = fdBrakeState.outCharFilter or doGetPlayers(val)
                    fdBrakeState.outCharFilter = outCharFilter
                    rayParams2.FilterDescendantsInstances = outCharFilter
                    local new2Res = clampedVal > 0 and doNew2(playerHitboxPosition, playerVelocity, clampedVal, outCharFilter) or Vector3.zero
                    local list = {
                        {
                            plr = fdBrakeState.targetPlr,
                            char = char,
                            hp = helperFn(playerHealth) and playerHealth or 100,
                            rawHead = playerHitboxPosition,
                            head = playerHitboxPosition + new2Res,
                            chest = playerHitboxPosition2,
                            predChest = playerHitboxPosition2 and (playerHitboxPosition2 + new2Res) or nil,
                            pelvis = playerHitboxPosition3,
                            isMoving = new2Res.Magnitude > 0.55,
                            name = fdBrakeState.targetName,
                        },
                    }
                    local vec3 = Vector3.new(fdBrakeState.dest.X, fdBrakeState.destEyeY or (val2.Y + fdBrakeState.eyeOffset.Y), fdBrakeState.dest.Z)
                    local _, listItem, val5, isEnabled = doNew3(vec3, list)
                    local _, val6, val7, isEnabled2 = nil, nil, nil, false
                    if not listItem then
                        _, val6, val7, isEnabled2 = doNew3(val2 + fdBrakeState.eyeOffset, list)
                    end
                    if not listItem and not val6 and wallbangPeekCtrl:get() then
                        local getDamageRes, val8 = doGetDamage(vec3, list[1])
                        local minDmgVal = minDmgCtrl:get()
                        if getDamageRes >= minDmgVal or (getDamageRes > 0 and getDamageRes >= list[1].hp) then
                            listItem, val5, isEnabled = list[1], val8, false
                        end
                    end
                    if listItem or val6 then
                        fdBrakeState.lostTargetCount = 0
                        fdBrakeState.hitPoint = val5 or val7 or fdBrakeState.hitPoint
                        fdBrakeState.isPredTarget = (isEnabled or isEnabled2) == true
                        fdBrakeState.targetOrigPos = playerHitboxPosition
                    else
                        fdBrakeState.lostTargetCount = fdBrakeState.lostTargetCount + 1
                    end
                end
                if fdBrakeState.lostTargetCount >= 2 then
                    cond2 = true
                end
            end
            if not fdBrakeState.arrivedAt then
                if doNew(val3).Magnitude < 1.2 and doNew(fdBrakeState.dest - val2).Magnitude > 0.9 then
                    fdBrakeState.outStuckSince = fdBrakeState.outStuckSince or now
                    if (now - fdBrakeState.outStuckSince) > 0.25 then
                        cond2 = true
                    end
                else
                    fdBrakeState.outStuckSince = nil
                end
            end
            if not cond or fdBrakeState.fired or cond2 or now >= fdBrakeState.deadline then
                fdBrakeState.phase = "return"
                fdBrakeState.brakeUntil = 0
                fdBrakeState.stuckSince = nil
                fdBrakeState.outStuckSince = nil
                fdBrakeState.arrivedAt = nil
                fdBrakeState.retreatStart = now
                fdBrakeState.teleported = false
                fdBrakeState.deadline = now + math.max(1.25, (val2 - fdBrakeState.origin).Magnitude / 8 + 0.65)
            else
                local dotRes = checkDot(camera, val2, val3, fdBrakeState.dest, now, 0.55)
                if dotRes then
                    fdBrakeState.arrivedAt = fdBrakeState.arrivedAt or now
                    if fdBrakeState.lostTargetCount >= 1 then
                        fdBrakeState.phase = "return"
                        fdBrakeState.brakeUntil = 0
                        fdBrakeState.stuckSince = nil
                        fdBrakeState.outStuckSince = nil
                        fdBrakeState.arrivedAt = nil
                        fdBrakeState.retreatStart = now
                        fdBrakeState.teleported = false
                        fdBrakeState.deadline = now + math.max(1.25, (val2 - fdBrakeState.origin).Magnitude / 8 + 0.65)
                    else
                        fdBrakeState.deadline = math.min(fdBrakeState.deadline, fdBrakeState.arrivedAt + 0.24)
                    end
                end
            end
        elseif fdBrakeState.phase == "return" then
            if dtTeleportCtrl:get() == true and fdBrakeState.fired and not fdBrakeState.teleported and (now - fdBrakeState.retreatStart) >= 0.06 then
                if aa and type(aa.force_teleport) == "function" and rage and type(rage.is_dt_active) == "function" and rage.is_dt_active() then
                    fdBrakeState.teleported = true
                    pcall(aa.force_teleport)
                end
            end
            local magnitude = doNew(fdBrakeState.origin - val2).Magnitude
            if doNew(val3).Magnitude < 0.8 and magnitude > 0.5 then
                fdBrakeState.stuckSince = fdBrakeState.stuckSince or now
            else
                fdBrakeState.stuckSince = nil
            end
            if now >= fdBrakeState.deadline or (fdBrakeState.stuckSince and (now - fdBrakeState.stuckSince) > 0.38) or checkDot(camera, val2, val3, fdBrakeState.origin, now, 0.35, true) then
                if cond then
                    updatePhase2(now)
                else
                    updatePhase()
                end
            end
        end
    end
    local function step()
        if (input and input.is_typing and input.is_typing()) or (ui and ui.is_menu_open and ui.is_menu_open()) then
            if fdBrakeState.phase ~= "idle" then updatePhase() resetVisShown() end
        else
            doIsActive()
        end
        if hasRage then requestAim("peek", fdBrakeState.phase == "out") end
    end
    local renderSteppedConn = runServiceService.RenderStepped:Connect(function()
        local ok, err = pcall(step)
        if not ok then
            updatePhase()
            resetVisShown()
            pcall(requestAim,"peek",false)
            log("AI Peek: " .. tostring(err))
        end
    end)
    dreamPaint = function()
        if fdBrakeState.cleaned then
            return
        end
        pcall(drawFromRgb, workspaceService.CurrentCamera)
    end
    onPeekShot = function()
        if fdBrakeState.cleaned then
            return
        end
        doIsDtActive(globals.realtime())
        if fdBrakeState.phase ~= "out" then
            return
        end
        local isDtShifting = waitDtShotCtrl:get() == true and rage and type(rage.is_dt_active) == "function" and rage.is_dt_active() and type(rage.is_dt_shifting) == "function" and rage.is_dt_shifting()
        if isDtShifting and not fdBrakeState.firstShotTime then
            fdBrakeState.firstShotTime = globals.realtime()
        else
            fdBrakeState.fired = true
        end
    end
    dreamShutdown = function()
        fdBrakeState.cleaned = true
        if renderSteppedConn then
            pcall(function() renderSteppedConn:Disconnect() end)
        end
        updatePhase()
        requestAim("peek",false)
        for i = 1, 16 do
            pcall(function() ringTbl.ring[i]:Destroy() end)
            pcall(function() ringTbl.rangeRing[i]:Destroy() end)
        end
        for i = 1, 12 do
            pcall(function() ringTbl.box[i]:Destroy() end)
        end
        pcall(function() ringTbl.line:Destroy() end)
        pcall(function() ringTbl.dot:Destroy() end)
        pcall(function() ringTbl.shotLine:Destroy() end)
        pcall(function() ringTbl.shotDot:Destroy() end)
        pcall(function() ringTbl.label:Destroy() end)
    end
end
local dreamReady = false
if game and RaycastParams and Enum and Vector3 and Color3 and hasDrawing and entity and entity.get_enemies then
    local ok, err = pcall(installDreamPeek)
    dreamReady = ok
    if not ok then log("AI Peek initialization: " .. tostring(err)) end
end
local peekHold = { down = false }

local function releaseNativePeek()
    local ref = peekHold.owned
    if ref and ref:get() == true then ref:set(false) end
    peekHold.owned = nil
end

local function updateNativePeek(held)
    if not held or not settings.nativePeekHold then
        releaseNativePeek()
        peekHold.down = false
        return
    end
    if peekHold.down then return end
    peekHold.down = true
    local ref = findNativePeek()
    if not ref then
        log("Native Peek Assist was not found in ui.list.")
        return
    end
    if not ref:get() then
        ref:set(true)
        if ref:get() == true then peekHold.owned = ref end
    end
end

if not dreamReady then
toggleControl(peekExtra, "Hold native Peek Assist", "nativePeekHold", function(value)
    settings.nativePeekHold = value
    if not value then releaseNativePeek() end
end)

peekExtra:new_button("Toggle native Peek Assist", function()
    local ok, enabled = pcall(function()
        local ref = findNativePeek()
        if not ref then return nil end
        local value = not ref:get()
        peekHold.owned = nil
        ref:set(value)
        return value
    end)
    if not ok then log(tostring(enabled))
    elseif enabled == nil then log("Native Peek Assist was not found in ui.list.")
    else log(enabled and "Native Peek Assist on." or "Native Peek Assist off.") end
end)

end
local hasPosition = entity and entity.get_local_player and entity.get_player_position
local peekTrace = (trace and (trace.line or trace.trace_line)) or client.trace_line
local canPeek = not dreamReady and hasPosition and hasRage and peekTrace and Vector3 and game
    and entity.is_alive and (entity.get_enemies or entity.get_players) and entity.get_player_hitbox_position
if canPeek then
    toggleControl(peekSection, "AI Peek", "aiPeek")
    sliderControl(peekSection, "Max strafe", "peekRange", 2, 10, " studs")
    sliderControl(peekSection, "Shot window", "peekWait", 150, 1000, " ms")
    peekSection:new_label("Hold Alt to scan. Release to cancel. One peek per hold.")
else
    settings.aiPeek = false
end
if not dreamReady and hasDrawing and hasPosition then
    toggleControl(peekExtra, "Enable Peek Guide", "peek")
    toggleControl(peekExtra, "World marker", "peekMarker")
    toggleControl(peekExtra, "Distance below crosshair", "peekDistance")
    peekSection:new_label("The bind also marks your return point when the guide is on.")
end

local featureBinds = {
    { key = TANK_KEY, apply = function() setAntiAim(not settings.antiAim) end },
    { key = RESOLVER_KEY, apply = function() setResolver(not settings.resolver) end },
}
if input and input.on_key_press then
    for _, bind in ipairs(featureBinds) do
        bind.registered = pcall(input.on_key_press, bind.key, function() bind.requested = true end)
    end
end

local function readFeatureBinds()
    local typing = input and input.is_typing and input.is_typing()
    for _, bind in ipairs(featureBinds) do
        local pressed = bind.requested
        bind.requested = false
        if not bind.registered and input and input.is_key_down then
            local down = input.is_key_down(bind.key) == true
            pressed = down and not bind.down
            bind.down = down
        end
        if pressed and not typing then applyChange(bind.apply) end
    end
end

local drawings = {}
local WHITE, DIM, BLACK
if hasDrawing then WHITE, DIM, BLACK = rgb(255, 255, 255), rgb(174, 174, 174), rgb(0, 0, 0) end
local function overlay(kind, px, py, width, height, tint, value, centered)
    if not hasDrawing then return nil end
    local draw = Drawing.new(kind)
    draw.Visible = false
    draw.ZIndex = 95
    draw.Color = tint
    if kind == "Text" then
        draw.Font = 0
        draw.Outline = true
        draw.Center = centered == true
        draw.Text = value or ""
    elseif kind == "Square" then
        draw.Filled = true
    end
    local item = { draw = draw, kind = kind, x = px, y = py, w = width, h = height, text = value }
    drawings[#drawings + 1] = item
    return item
end

local function setOverlay(item, visible, alpha)
    if not item then return end
    if item.visible ~= visible then
        item.draw.Visible = visible
        item.visible = visible
    end
    if visible and item.alpha ~= alpha then
        item.draw.Transparency = alpha
        item.alpha = alpha
    end
end

local function setText(item, value)
    if item and item.text ~= value then
        item.draw.Text = value
        item.text = value
    end
end

local function positionOverlay(item, px, py, scale)
    if not item then return end
    local x, y = px + item.x * scale, py + item.y * scale
    if item.px ~= x or item.py ~= y then
        item.draw.Position = positionVector(x, y)
        item.px, item.py = x, y
    end
    if item.scale ~= scale then
        if item.kind == "Text" then
            item.draw.Size = math.max(9, math.floor(item.w * scale + 0.5))
        elseif item.kind == "Square" then
            item.draw.Size = positionVector(item.w * scale, item.h * scale)
            item.draw.Rounding = math.min(item.h * scale / 2, 5)
        elseif item.kind == "Circle" then
            item.draw.Radius = item.w * scale
        end
        item.scale = scale
    end
end

local watermark = {
    overlay("Square", 0, 0, 288, 55, BLACK),
    overlay("Square", 14, 15, 6, 6, WHITE),
    overlay("Text", 31, 8, 15, 0, WHITE, WATERMARK_TITLE),
    overlay("Text", 175, 9, 13, 0, WHITE, "--:--:--"),
    overlay("Text", 249, 10, 11, 0, DIM, "MSK"),
    overlay("Text", 14, 36, 11, 0, DIM, "PENABLOX"),
    overlay("Text", 123, 36, 11, 0, DIM, ""),
}
local indicator = {
    overlay("Text", -56, -10, 23, 0, WHITE, "‹", true),
    overlay("Text", 56, -10, 23, 0, WHITE, "›", true),
    overlay("Text", 0, 24, 15, 0, WHITE, CROSSHAIR_TITLE, true),
    overlay("Text", 0, 44, 11, 0, DIM, "", true),
    overlay("Text", 0, 59, 10, 0, DIM, "", true),
    overlay("Text", 0, 74, 10, 0, DIM, "", true),
}
local originRing = overlay("Circle", 0, 0, 9, 0, WHITE)
local originText = overlay("Text", 0, 12, 12, 0, WHITE, "PEEK ORIGIN", true)
local peekPlate = canPeek and overlay("Square", -112, 88, 224, 24, BLACK)
local peekLine = canPeek and overlay("Square", 0, 110, 30, 2, WHITE)
local distanceText = overlay("Text", 0, 91, 12, 0, DIM, "", true)
if originRing then
    originRing.draw.Filled = false
    originRing.draw.Thickness = 1
end

local guide = { round = roundSerial }
local function clearGuide()
    guide.anchor, guide.distance, guide.px, guide.py = nil, nil, nil, nil
    guide.round = roundSerial
end

local sampleErrors = {}
local function safeSample(sample, argument)
    local ok, err = pcall(sample, argument)
    if ok then
        sampleErrors[sample] = nil
    elseif sampleErrors[sample] ~= tostring(err) then
        sampleErrors[sample] = tostring(err)
        log(sampleErrors[sample])
    end
    return ok
end

local function samplePeek(held)
    if guide.round ~= roundSerial then clearGuide() end
    if not settings.peek or not held or not hasPosition then
        clearGuide()
        return
    end
    local player = entity.get_local_player()
    if not player or (entity.is_alive and not entity.is_alive(player)) then
        clearGuide()
        return
    end
    local position = entity.get_player_position(player)
    if not position then
        clearGuide()
        return
    end
    if not guide.anchor then guide.anchor = position end
    local anchor = guide.anchor
    local dx, dy, dz = position.X - anchor.X, position.Y - anchor.Y, position.Z - anchor.Z
    guide.distance = math.sqrt(dx * dx + dy * dy + dz * dz)
    guide.px, guide.py = nil, nil
    if settings.peekMarker and render and render.world_to_screen then
        local px, py, visible = render.world_to_screen(anchor)
        if visible and type(px) == "number" and type(py) == "number" then
            guide.px, guide.py = px, py
        end
    end
end

-- One excursion per key press. Only the native Ragebot selects and fires.
local excursion = {}
local function releasePeekAim()
    requestAim("peek",false)
end
local function stopPeek(status)
    local s = excursion
    if s.moving then pcall(function() s.hum:Move(Vector3.new(0,0,0), false) end) end
    releasePeekAim()
    excursion = { status = status, done = status ~= nil }
end

local function flat(x,z)
    return Vector3.new(x,0,z)
end

local function pathClear(from, to, enemy)
    local fraction, hit = peekTrace(from, to)
    if fraction and fraction >= 0.999 then return true end
    if not enemy or not hit then return false end
    return hit == enemy or (type(hit) == "number" and entity.get_player_slot and entity.get_player_slot(enemy) == hit)
end

local function exposed(eye, enemy)
    for _, part in ipairs({"chest","head"}) do
        local point = entity.get_player_hitbox_position(enemy, part)
        if point and pathClear(eye, point, enemy) then return true end
    end
    return false
end

local function scanPeek(s, eye, pos)
    local camera = workspace and workspace.CurrentCamera
    local right = camera and camera.CFrame.RightVector
    if not right then return end
    local axis = flat(right.X,right.Z)
    if axis.Magnitude < 0.01 then return end
    axis = axis.Unit
    local enemies = entity.get_enemies and entity.get_enemies() or entity.get_players(true)
    if not enemies or #enemies == 0 then return end
    local candidates = {}
    for i=1,math.min(4,#enemies) do
        local enemy = enemies[(s.offset+i-1)%#enemies+1]
        if enemy ~= s.player and entity.is_alive(enemy)
            and not (plist and plist.get and plist.get(enemy,"Whitelist") == true) then
            if exposed(eye,enemy) then return pos,enemy,0 end
            candidates[#candidates+1] = enemy
        end
    end
    s.offset = (s.offset + 4) % #enemies
    if #candidates == 0 then return end
    local blocked = {}
    for step=1,math.ceil(settings.peekRange/2) do
        local dist = math.min(step*2,settings.peekRange)
        for side=-1,1,2 do
            if not blocked[side] then
                local delta = axis * (side*dist)
                local margin = axis * (side*(dist+0.65))
                local dest = pos+delta
                if not pathClear(eye,eye+margin) or not pathClear(pos,pos+margin)
                    or pathClear(dest,dest+Vector3.new(0,-5,0)) then
                    blocked[side] = true
                else
                    for _,enemy in ipairs(candidates) do
                        if exposed(eye+delta,enemy) then return dest,enemy,side end
                    end
                end
            end
        end
        if blocked[-1] and blocked[1] then break end
    end
end

local function returnPeek(s,now)
    s.status,s.goal,s.deadline = "RETURN",s.origin,now+1.6
    releasePeekAim()
end
if not dreamReady then
onPeekShot = function()
    local s = excursion
    if s.goal and s.status ~= "RETURN" then returnPeek(s,os.clock()) end
end

end
local function drivePeek(held,now)
    local s = excursion
    if not held or not settings.aiPeek then
        if s.status then stopPeek() end
        return
    end
    if s.done then return end
    local player = entity.get_local_player()
    if not player or not entity.is_alive(player) or (s.round and s.round ~= roundSerial) then
        stopPeek("CANCELLED")
        return
    end
    local pos = entity.get_player_position(player)
    if not pos then stopPeek("CANCELLED") return end
    if not s.status then
        local character = game:GetService("Players").LocalPlayer.Character
        s.hum = character and character:FindFirstChildOfClass("Humanoid")
        if not s.hum then stopPeek("NATIVE ONLY") return end
        s.status,s.origin,s.player,s.round = "SCAN",pos,player,roundSerial
        s.nextScan,s.offset = 0,0
    end
    if (pos-s.origin).Magnitude > settings.peekRange+2 then stopPeek("CANCELLED") return end
    if s.status == "SCAN" then
        if now < s.nextScan then return end
        s.nextScan = now+0.12
        if movement and movement.is_grounded and not movement.is_grounded(player) then return end
        local eye = client.eye_position and client.eye_position() or entity.get_player_hitbox_position(player,"head")
        if not eye then return end
        local goal, enemy, side = scanPeek(s,eye,pos)
        if not goal then return end
        s.goal,s.enemy,s.deadline = goal,enemy,now+1.25
        s.status = side == -1 and "< LEFT" or side == 1 and "RIGHT >" or "READY"
    end
    local delta = flat(s.goal.X-pos.X,s.goal.Z-pos.Z)
    if s.status == "RETURN" then
        if delta.Magnitude <= 0.38 then stopPeek("HOME") return end
        if now >= s.deadline then stopPeek("BLOCKED") return end
    elseif now >= s.deadline or not entity.is_alive(s.enemy) then
        returnPeek(s,now)
        delta = flat(s.goal.X-pos.X,s.goal.Z-pos.Z)
    elseif s.status == "READY" or delta.Magnitude <= 0.32 then
        if s.status ~= "HOLD" then
            s.status,s.deadline = "HOLD",now+settings.peekWait/1000
            requestAim("peek",true)
        end
        delta = flat(0,0)
    end
    s.moving = true
    s.hum:Move(delta.Magnitude > 0.01 and delta.Unit * math.min(1,delta.Magnitude*1.6) or flat(0,0),false)
end

local function samplePeekBind()
    local held = peekBind:get() == true or (input and input.is_key_down and input.is_key_down(PEEK_KEY))
    held = held and not (input and input.is_typing and input.is_typing()) and not (ui and ui.is_menu_open and ui.is_menu_open())
    updateNativePeek(held)
    if settings.aiPeek or excursion.status then drivePeek(held,os.clock()) end
    if hasDrawing then samplePeek(held) end
end
local nextCombat, nextPeek, nextClock, nextSweep, nextViewport = 0, 0, 0, 0, 0
local lastFrame = os.clock()
local width, height = 0, 0
local fps, antiAimSide, online = 60, 0, false

local function sampleCombat(now)
    sampleMovement()
    antiAimSide = 0
    if settings.antiAim and settings.crosshair and aa.get_info then
        local info = aa.get_info()
        antiAimSide = info and (info.desync_side or info[3]) or 0
    end
    if not settings.resolver then return end
    syncRage(now, true)
    local _, _, key = currentTarget()
    adaptResolver(key, now)
    if now < nextSweep then return end
    nextSweep = now + 0.25
    for slot, record in pairs(records) do
        if next(record.overrides) ~= nil or (slot == key and next(record.angleMisses)) then
            syncTargetOverrides(record, now)
        end
    end
    for id, shot in pairs(shots) do
        if now - shot.time > SHOT_LIFETIME or records[shot.key] ~= shot.record then shots[id] = nil end
    end
end

local function readEpoch()
    if os.time then return os.time() end
    if DateTime and DateTime.now then return DateTime.now().UnixTimestamp end
end

local function sampleClock()
    if not settings.hud or not hasDrawing then return end
    local ok, epoch = pcall(readEpoch)
    if ok and type(epoch) == "number" then
        local msk = math.floor((epoch + 10800) % 86400)
        setText(watermark[4], string.format("%02d:%02d:%02d", math.floor(msk / 3600), math.floor(msk / 60) % 60, msk % 60))
    end
    local pingOk, ping = false, nil
    if client.latency then pingOk, ping = pcall(client.latency) end
    online = pingOk and type(ping) == "number" and ping >= 0
    local text = settings.hudDetail and string.format("%.0f FPS", fps) or ""
    if settings.hudDetail and online then text = text .. string.format("  /  %.0f ms", ping * 1000) end
    setText(watermark[7], text)
end

local function readViewport()
    if render and render.screen_size then
        local w, h = render.screen_size()
        if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            width, height = w, h
            return
        end
    end
    local camera = workspace and workspace.CurrentCamera
    if camera and camera.ViewportSize then
        width, height = camera.ViewportSize.X, camera.ViewportSize.Y
    end
end

local function drawOverlays(now)
    if not hasDrawing or width <= 0 or height <= 0 then return end
    local menuOpen = ui and ui.is_menu_open and ui.is_menu_open()
    local drawCross = settings.crosshair and not menuOpen and (settings.antiAim or settings.resolver)
    local centerX, centerY = width * 0.5, height * 0.5
    local fit = math.max(0.65, math.min(1, width / 900, height / 570))
    local markFit = math.max(0.2, math.min(1, (width - 24) / 288))
    local markX = width - 12 - 288 * markFit

    for index, item in ipairs(watermark) do
        local alpha = 1
        if index == 1 then alpha = 0.38 end
        if index == 2 then alpha = online and now % 1.65 < 0.88 and 0.95 or 0.28 end
        if settings.hud then positionOverlay(item, markX, 12, markFit) end
        setOverlay(item, settings.hud, alpha)
    end

    if drawCross then
        local binds = settings.antiAim and TANK_KEY .. " TANK" or ""
        if settings.resolver then
            local nextBind = RESOLVER_KEY .. " RESOLVER"
            binds = binds == "" and nextBind or binds .. "  /  " .. nextBind
        end
        setText(indicator[4], binds)
        setText(indicator[5], settings.antiAim and movementLabel:upper() or "")
        if settings.resolverFeedback and settings.resolver then
            setText(indicator[6], string.format("HIT %d  /  ANGLE MISS %d", feedback.hits, feedback.misses))
        end
    end
    for index, item in ipairs(indicator) do
        local alpha = 1
        if index == 1 then alpha = antiAimSide == -1 and 1 or 0.36 end
        if index == 2 then alpha = antiAimSide == 1 and 1 or 0.36 end
        if drawCross then positionOverlay(item, centerX, centerY, fit) end
        local visible = drawCross and (index ~= 6 or (settings.resolverFeedback and settings.resolver))
        setOverlay(item, visible, alpha)
    end

    local anchored = settings.peek and guide.anchor ~= nil and not menuOpen
    local mark = anchored and settings.peekMarker and guide.px ~= nil
    if mark then
        positionOverlay(originRing, guide.px, guide.py, fit)
        positionOverlay(originText, guide.px, guide.py, fit)
    end
    setOverlay(originRing, mark, 0.82)
    setOverlay(originText, mark, 0.9)
    local status = not menuOpen and excursion.status
    local showAI = type(status) == "string"
    if showAI and peekPlate then
        local side = status == "< LEFT" and -1 or status == "RIGHT >" and 1 or 0
        local offset = status == "SCAN" and math.sin(now*4)*78 or side*78
        positionOverlay(peekPlate,centerX,centerY,fit)
        positionOverlay(peekLine,centerX+(offset-15)*fit,centerY,fit)
    end
    setOverlay(peekPlate,showAI,0.68)
    setOverlay(peekLine,showAI,0.86)
    local distance = showAI or anchored and settings.peekDistance and guide.distance ~= nil
    if distance then
        local label = status and ("AI PEEK  /  " .. status) or "PEEK"
        if anchored and settings.peekDistance and guide.distance then
            label = label .. string.format("  /  %.1f studs",guide.distance)
        end
        setText(distanceText, label)
        positionOverlay(distanceText, centerX, centerY, fit)
    end
    setOverlay(distanceText, distance, 0.92)
end

local menuWasOpen, nextMenuCheck = false, 0
if refreshPage then refreshPage(true) end
local function paint(dt)
    local now = os.clock()
    if type(dt) ~= "number" or dt <= 0 then dt = now - lastFrame end
    lastFrame = now
    fps = fps + (1 / math.clamp(dt, 0.001, 1) - fps) * 0.1
    if refreshPage and now >= nextMenuCheck then
        nextMenuCheck=now+0.12
        local open = not ui or not ui.is_menu_open or ui.is_menu_open()
        if open then refreshPage(not menuWasOpen) end
        menuWasOpen=open
    end
    readFeatureBinds()
    if canJump and settings.jumpScout and not safeSample(sampleJump) then
        pcall(requestAim,"jump",false)
    end
    if now >= nextCombat then
        nextCombat = now + 0.13
        safeSample(sampleCombat, now)
    end
    if dreamReady then
        dreamPaint()
    elseif now >= nextPeek then
        nextPeek = excursion.goal and now or now + 0.04
        if not safeSample(samplePeekBind) then stopPeek("NATIVE ONLY") clearGuide() end
    end
    if hasDrawing then
        if now >= nextClock then
            nextClock = now + 0.3
            safeSample(sampleClock)
        end
        if now >= nextViewport then
            nextViewport = now + 0.35
            safeSample(readViewport)
        end
        drawOverlays(now)
    end
end

client.set_event_callback("paint", paint)
client.set_event_callback("shutdown", function()
    if ownsClanTag then pcall(setClanTag, false) end
    pcall(requestAim,"jump",false)
    if dreamReady then dreamShutdown() else stopPeek() end
    pcall(releaseNativePeek)
    pcall(setAntiAim, false)
    pcall(setResolver, false)
    for _, item in ipairs(drawings) do pcall(function() item.draw:Destroy() end) end
end)
if canSetClanTag then
    local ok, err = pcall(setClanTag, settings.clanTag)
    if not ok then
        settings.clanTag = false
        pcall(refreshControls)
        syncing = false
        log(tostring(err))
    end
end
log("Ready. Open gothicadeath in the native penablox sidebar.")
