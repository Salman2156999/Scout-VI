-- Scout's backup: a second copy of the saved locations, in its own file (scripts/.data/ScoutBackup.json).
-- VISE gives each script one file, and stops writing to it for the session when it is damaged. So the copy
-- needs a script of its own. It has no tick, calls no native, and does something only when Scout asks.

local coming = nil -- the copy being received

-- Scout sends a copy in parts: vise.exports carries 1,024 values a call at most.
vise.exports.provide("scout_backup.begin", function(head)
    coming = { head = head, places = {} }
    return true
end)

vise.exports.provide("scout_backup.add", function(places)
    if coming == nil then
        return false
    end
    for _, place in ipairs(places) do
        table.insert(coming.places, place)
    end
    return true
end)

-- Written in one go, only when every part has come, and never over a later copy.
vise.exports.provide("scout_backup.commit", function()
    local copy = coming
    coming = nil
    if copy == nil or #copy.places ~= copy.head.count then
        return false
    end
    local kept = vise.storage.get("backup")
    if type(kept) == "table" and type(kept.seq) == "number"
        and (kept.seq >= copy.head.seq or (type(kept.format) == "number" and kept.format > copy.head.format)) then
        return false -- a later copy is never replaced: Scout has not seen it
    end
    copy.head.places = copy.places
    return vise.storage.set("backup", copy.head) == true
end)

vise.exports.provide("scout_backup.head", function()
    local kept = vise.storage.get("backup")
    if type(kept) ~= "table" then
        return nil
    end
    local head = {}
    for key, value in pairs(kept) do
        if type(value) ~= "table" then
            head[key] = value
        end
    end
    return head
end)

vise.exports.provide("scout_backup.read", function(from, count)
    local kept = vise.storage.get("backup")
    local out = {}
    if type(kept) == "table" and type(kept.places) == "table" then
        for i = from, math.min(#kept.places, from + count - 1) do
            table.insert(out, kept.places[i])
        end
    end
    return out
end)
