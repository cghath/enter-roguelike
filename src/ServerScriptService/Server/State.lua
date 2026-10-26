-- What the server's parts share: GServer and the modules beside this one each keep their own section of the game,
-- and G holds what more than one of them needs: the run's changing state (runActive, runMode and so on) and every
-- function or table one part makes and another uses. GServer requires the parts in order, so each finds what the
-- earlier ones made; a part that needs something made later looks it up in G when it's used, not when it loads.
--
-- Reading a key nobody has set is an error, so a part that looks for something too early (or a misspelt name)
-- fails at once when the server starts, not quietly later. The few that are allowed to be nil are listed here.
local MAYBE = {
	remix = true, -- this run's layouts (between runs, none)
	daily = true, -- today's daily, while a daily run is going
}
local G = setmetatable({}, {
	__index = function(_, key)
		if MAYBE[key] then return nil end
		error("G." .. tostring(key) .. " isn't set (yet)", 2)
	end,
})
return G :: any
