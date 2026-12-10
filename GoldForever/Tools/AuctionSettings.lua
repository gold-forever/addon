-- Gold Forever: the auction house's saved settings (the rule, durations, quantities, lists, sale
-- profiles), read by the panel, its hub pages, the lists and the purchase ledger.

local _, ns = ...
local Post = ns.Post

function ns.auctionSettings()
	-- The saved table as it is, once there: no defaults made on every call (it is read per row).
	local s = ns.db().settings.auction or ns.settings("auction")
	s.durations = s.durations or {}
	s.quantities = s.quantities or {}
	-- Once: "1s" was the default written into every saved rule, so it moves to the new default, the
	-- smallest step; a 1 silver chosen after this is kept.
	if not s.undercutStep then
		if s.rule.undercut == "1s" then
			s.rule.undercut = nil
		end
		s.undercutStep = true
	end
	-- Once (addon#113): "step" was the default written into every saved rule, so it moves to the new one,
	-- the lowest price matched; a step chosen after this is kept. The maximum is gone, so its values go too.
	if not s.undercutMatch then
		if s.rule.undercut == "step" then
			s.rule.undercut = nil
		end
		s.rule.maximum, s.rule.volatileMaximum = nil, nil
		s.undercutMatch = true
	end
	for k, v in pairs(Post.DEFAULT) do
		if s.rule[k] == nil then
			s.rule[k] = v
		end
	end
	return s
end

-- Whether the logged-in character sees a sale profile: one for every character, or its own (addon#16).
function ns.profileForMe(p)
	return ns.Shopping.forCharacter(p, UnitGUID and ns.readable(UnitGUID("player")))
end

-- The active sale profile (the Selling rules page), or nil; another character's is not this one's.
function ns.activeProfile(s)
	s = s or ns.auctionSettings()
	local p = s.profile and s.profiles and s.profiles[s.profile]
	return p and ns.profileForMe(p) and p or nil
end
