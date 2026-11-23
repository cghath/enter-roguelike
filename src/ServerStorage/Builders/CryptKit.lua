-- Lays the Blender crypt kit over floor 1's hand-built plain parts: wall-top edging over the wall caps (and a corner
-- piece where two caps meet), stone pillars over the boss room's pillars and the door posts, and kit coffins, bone
-- heaps, braziers and the throne over the plain ones. The kit is ServerStorage.CryptKit (art/blender's crypt kit): a
-- MeshPart named Kit_<piece> anywhere inside, its middle at the middle of its box, Y up, its front toward -Z. A piece
-- missing from there means that kind of part stays plain (the report says which).
-- Nothing about play changes: every kit piece is anchored, collides with nothing and is invisible to raycasts, in a
-- "Kit" folder under the room's Decor folder. The solid posts and pillars stay where they are, only unseen, so they
-- stop players and bullets exactly as before. The plain decor a piece replaces (caps, post and pillar trim, coffins
-- with their lids and crosses, heaped bones and skulls, braziers, the throne) moves to ServerStorage.CryptKitHeld.<room>,
-- out of the workspace, so players' screens don't draw or load it; one holding a light, an effect or a Base attribute
-- (the screen flickers those) is hidden where it is instead. The walls, the brazier fires and the banners are untouched.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(), and .undo() to put floor 1
-- back as it was. Each build first undoes the one before, so it can be run any number of times.
-- Order: floor 1's last step, after Rock, CryptDressing, Candles, Doors, Atmosphere and CryptPolish. Any of those can
-- be run again afterwards without running this again (none of them looks for the parts this moves, and CryptPolish
-- only recolours). To take floor 1 back, run this one's undo() before CryptPolish's: CryptPolish's undo only reaches
-- parts in the workspace, so the ones held here must be back first.
local B = {}

local SS = game:GetService("ServerStorage")
-- Floor 1's room folders (the same name under Dungeon.Solid, Dungeon.Floors and Dungeon.Decor). Nothing else is touched.
local ROOMS = { "start", "hall", "chapel", "reliquary", "armory", "ossuary", "gate", "crypt", "Corridors" }
local BOSS = "crypt" -- the Keeper's Crypt, the boss room: the only one with pillars and the throne
local HELD = "CryptKitHeld" -- the ServerStorage folder the replaced plain parts wait in, one folder per room
local SET = {
	-- Wall caps: how far a kit cap piece may be stretched (or squeezed) along its length to fill a cap exactly
	-- (1.2 = 20% either way). A run uses the fewest pieces that stay within this.
	capStretch = 1.2,
	-- How much neighbouring pieces in a cap's run overlap (0 = end to end; the run's ends stay where the cap's were).
	capLap = 0,
	-- Two caps at right angles whose tops overlap at least this much each way meet at a corner (one corner piece).
	cornerMin = 0.5,
	-- Corners closer together than this are the same corner.
	cornerSame = 1.5,
	-- How far sideways a post's or pillar's cap (and base) may sit from the post's middle and still be its own.
	capReach = 1,
	-- A boss pillar's kit piece reaches this far above its PillarCap's top.
	pillarAbove = 0.05,
	-- A Lid within this many studs (sideways, middle to middle) of a coffin belongs to it; a Cross within this many.
	lidReach = 3,
	crossReach = 4.5,
	-- Bones and skulls closer together than this (sideways, middle to middle) lie in the same heap.
	boneGap = 2.5,
	-- A heap of at least this many bones and skulls becomes one kit bone pile; smaller groups and strays stay plain.
	heapMin = 5,
	-- A group spread wider than this (studs, either way) is a trail of bones, not a heap: it stays plain.
	heapWide = 6,
	-- A Cross counts as a coffin's own only if it lies over the coffin, within this much of its edge.
	crossEdge = 0.5,
	-- Each bone or skull past heapMin makes the pile this much bigger (0.04 = 4%), up to heapMax times its own size.
	heapGrow = 0.04,
	heapMax = 1.4,
	-- How far a pile is turned either way, in degrees, picked by where it lies (so a rebuild looks the same). The kit's
	-- skulls face +Z, toward the camera, so it stays well short of a half turn.
	heapTurn = 35,
}
-- (Things that stop working out of the workspace: a part holding one is hidden in place instead of moved.)
local LIVE = { "Light", "ParticleEmitter", "Fire", "Smoke", "Sparkles", "Beam", "Trail", "Sound" }

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- The kit's piece called name (Kit_<name>), or nil if ServerStorage.CryptKit doesn't hold it.
local function kitSrc(name: string): BasePart?
	local kit = SS:FindFirstChild("CryptKit")
	local src = kit and kit:FindFirstChild("Kit_" .. name, true)
	if src and src:IsA("BasePart") then return src end
	return nil
end

-- The box a part fills in the world (its lowest and highest corner), turned or not.
local function box(p: BasePart): (Vector3, Vector3)
	local cf, s = p.CFrame, p.Size / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local half = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	)
	return cf.Position - half, cf.Position + half
end

-- Only a part's turn about Y.
local function yaw(cf: CFrame): CFrame
	local _, y = cf:ToEulerAnglesYXZ()
	return CFrame.Angles(0, y, 0)
end

-- Sideways distance between two points.
local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- The room folder's own parts called name (direct children only, as floor 1 was built).
local function named(f: Instance?, name: string): { BasePart }
	local out: { BasePart } = {}
	for _, c in ipairs(f and f:GetChildren() or {}) do
		if c.Name == name and c:IsA("BasePart") then table.insert(out, c) end
	end
	return out
end

-- The nearest part of list (not yet used) whose middle is within reach of pos sideways; nil if none.
local function nearest(list: { BasePart }, pos: Vector3, reach: number, used: { [BasePart]: boolean }): BasePart?
	local best, bestD = nil, reach
	for _, p in ipairs(list) do
		local d = flat(p.Position, pos)
		if not used[p] and d <= bestD then best, bestD = p, d end
	end
	return best
end

-- Puts back what an earlier build did: the held parts go home, the hidden ones show again, the kit pieces go.
local function restore(): (number, number)
	local D = workspace:WaitForChild("Dungeon")
	local decorRoot = D:FindFirstChild("Decor")
	local back, shown = 0, 0
	-- (Every folder of that name, in case an interrupted run ever left more than one: none may be stranded.)
	for _, held in ipairs(SS:GetChildren()) do
		if held.Name == HELD then
			for _, f in ipairs(held:GetChildren()) do
				local home = decorRoot and decorRoot:FindFirstChild(f.Name)
				if home then
					for _, p in ipairs(f:GetChildren()) do
						p.Parent = home
						back += 1
					end
				end
				if #f:GetChildren() == 0 then f:Destroy() end
			end
			if #held:GetChildren() == 0 then held:Destroy() end
		end
	end
	for _, id in ipairs(ROOMS) do
		for _, group in ipairs({ "Solid", "Decor" }) do
			local g = D:FindFirstChild(group)
			local f = g and g:FindFirstChild(id)
			for _, p in ipairs(f and f:GetChildren() or {}) do
				if p:IsA("BasePart") and p:GetAttribute("KitT") ~= nil then
					p.Transparency = p:GetAttribute("KitT")
					p.CastShadow = p:GetAttribute("KitShadow") ~= false
					p:SetAttribute("KitT", nil)
					p:SetAttribute("KitShadow", nil)
					shown += 1
				elseif p:IsA("Folder") and p:GetAttribute("CryptKit") then
					p:Destroy()
				end
			end
		end
	end
	return back, shown
end

-- The fewest cap pieces (long ones a studs, short ones b; either may be nil) that fill len within capStretch.
local function capPlan(len: number, a: number?, b: number?): (number, number)
	for count = 1, 64 do
		local best, bestK = nil, math.huge
		for long = count, 0, -1 do
			local short = count - long
			if (long == 0 or a) and (short == 0 or b) then
				local k = len / (long * (a or 0) + short * (b or 0))
				if k <= SET.capStretch and k >= 1 / SET.capStretch and math.abs(math.log(k)) < bestK then
					best, bestK = long, math.abs(math.log(k))
				end
			end
		end
		if best then return best, count - best end
	end
	-- (Nothing fits that closely, e.g. a stub shorter than a short piece: the one piece nearest its length, fitted.)
	if a and (not b or math.abs(math.log(len / a)) < math.abs(math.log(len / b))) then return 1, 0 end
	return 0, 1
end

function B.build()
	local back, shown = restore()
	local D = workspace:WaitForChild("Dungeon")
	local solidRoot, floorRoot, decorRoot = D:FindFirstChild("Solid"), D:FindFirstChild("Floors"), D:FindFirstChild("Decor")
	local n = { caps = 0, capPieces = 0, corners = 0, posts = 0, postsPlain = 0, pillars = 0, coffins = 0, lids = 0, askew = 0,
		crosses = 0, heaps = 0, heapParts = 0, strays = 0, braziers = 0, thrones = 0, moved = 0, hidden = 0 }
	local noKit, missing = {}, {}
	local held = nil :: Folder?

	-- Floor 1's rooms, each with its folders, its floor's boxes (to tell a wall's inside from its outside), and the
	-- Kit folder its pieces go in (made when the first one does).
	local rooms = {}
	for _, id in ipairs(ROOMS) do
		local decor = decorRoot and decorRoot:FindFirstChild(id)
		if decor then
			local floors = floorRoot and floorRoot:FindFirstChild(id)
			local boxes = {}
			for _, p in ipairs(floors and floors:GetDescendants() or {}) do
				if p:IsA("BasePart") then table.insert(boxes, { box(p) }) end
			end
			table.insert(rooms, { id = id, decor = decor, solid = solidRoot and solidRoot:FindFirstChild(id), floorBoxes = boxes, kit = nil :: Folder? })
		else
			table.insert(missing, id)
		end
	end

	local function kitFolder(r): Folder
		if not r.kit then
			r.kit = folder(r.decor, "Kit")
			r.kit:SetAttribute("CryptKit", true) -- (how undo knows it's this one's)
		end
		return r.kit
	end
	-- The kit's piece called name, size studs, its middle at cf, in room r's Kit folder.
	local function kitPiece(r, name: string, size: Vector3, cf: CFrame)
		local p = (kitSrc(name) :: BasePart):Clone()
		p.Size = size
		p.CFrame = cf
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, true
		p.Parent = kitFolder(r)
		return p
	end
	-- A solid part a kit piece now covers: it still stops players and bullets, unseen.
	local function hide(p: BasePart)
		if p:GetAttribute("KitT") == nil then
			p:SetAttribute("KitT", p.Transparency)
			p:SetAttribute("KitShadow", p.CastShadow)
		end
		p.Transparency, p.CastShadow = 1, false
	end
	-- A plain decor part a kit piece replaces: out of the workspace, into the holding folder (or hidden, see the top).
	local function takeAway(r, p: BasePart)
		local live = p:GetAttribute("Base") ~= nil
		for _, d in ipairs(p:GetDescendants()) do
			for _, class in ipairs(LIVE) do
				if d:IsA(class) then live = true end
			end
		end
		if live then
			hide(p)
			n.hidden += 1
			return
		end
		if not held then held = (SS:FindFirstChild(HELD) :: Folder?) or folder(SS, HELD) end
		local h = held :: Folder
		p.Parent = h:FindFirstChild(r.id) or folder(h, r.id)
		n.moved += 1
	end
	local function need(name: string, what: string): boolean
		if kitSrc(name) then return true end
		table.insert(noKit, "Kit_" .. name .. " (" .. what .. " left plain)")
		return false
	end

	-- 1. Wall caps: each Cap becomes a run of long and short edging pieces along it, stretched evenly to fill it,
	-- standing on the Cap's bottom; then a corner piece where two caps cross at a right angle.
	local caps = {}
	for _, r in ipairs(rooms) do
		for _, p in ipairs(named(r.decor, "Cap")) do
			local lo, hi = box(p)
			table.insert(caps, { part = p, room = r, lo = lo, hi = hi, alongX = hi.X - lo.X >= hi.Z - lo.Z })
		end
	end
	local long, short = kitSrc("WallCap16"), kitSrc("WallCap8")
	if long or short then
		if not (long and short) then
			table.insert(noKit, (long and "Kit_WallCap8" or "Kit_WallCap16") .. " (caps made of the other length only)")
		end
		local a, b = long and long.Size.X, short and short.Size.X
		for _, c in ipairs(caps) do
			local r, lo, hi = c.room, c.lo, c.hi
			local len = c.alongX and hi.X - lo.X or hi.Z - lo.Z
			local across = c.alongX and hi.Z - lo.Z or hi.X - lo.X
			local mid = (lo + hi) / 2
			-- Its front (the kit's -Z) toward the room: the side with this room's floor under it.
			local perp = c.alongX and Vector3.zAxis or Vector3.xAxis
			local function onFloor(pos: Vector3): boolean
				for _, f in ipairs(r.floorBoxes) do
					if pos.X >= f[1].X and pos.X <= f[2].X and pos.Z >= f[1].Z and pos.Z <= f[2].Z then return true end
				end
				return false
			end
			local reach = across / 2 + 1.5
			local inward = (onFloor(mid + perp * reach) and not onFloor(mid - perp * reach)) and perp or -perp
			local turn = CFrame.lookAt(Vector3.zero, inward) -- (its RightVector runs along the cap)
			-- The pieces: short ones at alternate ends, long ones between.
			local nLong, nShort = capPlan(len, a, b)
			local seq = {}
			for _ = 1, nLong do table.insert(seq, "WallCap16") end
			for k = 1, nShort do table.insert(seq, k % 2 == 1 and 1 or #seq + 1, "WallCap8") end
			local natural = nLong * (a or 0) + nShort * (b or 0)
			local k = (len + SET.capLap * (#seq - 1)) / natural
			local at = -len / 2
			for _, name in ipairs(seq) do
				local s = (kitSrc(name) :: BasePart).Size
				local l = s.X * k
				kitPiece(r, name, Vector3.new(l, s.Y, s.Z), CFrame.new(Vector3.new(mid.X, lo.Y + s.Y / 2, mid.Z) + turn.RightVector * (at + l / 2)) * turn)
				at += l - SET.capLap
				n.capPieces += 1
			end
			n.caps += 1
		end
		if need("Corner", "cap corners") then
			local corners = {}
			for i = 1, #caps do
				for j = i + 1, #caps do
					local c1, c2 = caps[i], caps[j]
					local lo, hi = c1.lo:Max(c2.lo), c1.hi:Min(c2.hi)
					if c1.alongX ~= c2.alongX and hi.X - lo.X >= SET.cornerMin and hi.Z - lo.Z >= SET.cornerMin then
						local at = Vector3.new((lo.X + hi.X) / 2, math.min(c1.lo.Y, c2.lo.Y), (lo.Z + hi.Z) / 2)
						local same = false
						for _, o in ipairs(corners) do
							if (o - at).Magnitude < SET.cornerSame then same = true end
						end
						if not same then
							table.insert(corners, at)
							local s = (kitSrc("Corner") :: BasePart).Size
							kitPiece(c1.room, "Corner", s, CFrame.new(at + Vector3.new(0, s.Y / 2, 0)))
							n.corners += 1
						end
					end
				end
			end
		end
		for _, c in ipairs(caps) do takeAway(c.room, c.part) end
	else
		need("WallCap16", "wall caps")
		need("WallCap8", "wall caps")
	end

	-- 2. Door posts and the boss room's pillars: a kit pillar over each, from the floor to its cap's top, as wide as
	-- its cap (a pillar's as wide as its base). The solid part stays, unseen; its cap and base go.
	if need("Pillar", "posts and pillars") then
		-- (Every room's post caps, in case a post's cap sits in the next room's folder.)
		local postCaps, capRoom, used = {}, {}, {}
		for _, r in ipairs(rooms) do
			for _, p in ipairs(named(r.decor, "PostCap")) do
				table.insert(postCaps, p)
				capRoom[p] = r
			end
		end
		for _, r in ipairs(rooms) do
			for _, post in ipairs(named(r.solid, "Post")) do
				local cap = nearest(postCaps, post.Position, SET.capReach, used)
				if cap then
					used[cap] = true
					local bottom = (box(post)).Y
					local _, top = box(cap)
					kitPiece(r, "Pillar", Vector3.new(cap.Size.X, top.Y - bottom, cap.Size.Z), CFrame.new(post.Position.X, (top.Y + bottom) / 2, post.Position.Z) * yaw(cap.CFrame))
					hide(post)
					takeAway(capRoom[cap], cap)
					n.posts += 1
				else
					n.postsPlain += 1
				end
			end
			if r.id == BOSS then
				local bases, tops, taken = named(r.decor, "PillarBase"), named(r.decor, "PillarCap"), {}
				for _, pillar in ipairs(named(r.solid, "Pillar")) do
					local base = nearest(bases, pillar.Position, SET.capReach, taken)
					local cap = nearest(tops, pillar.Position, SET.capReach, taken)
					local foot = base or cap or pillar
					local lo = box(base or pillar)
					local _, hi = box(cap or pillar)
					local bottom, top = math.min(lo.Y, (box(pillar)).Y), hi.Y + SET.pillarAbove
					kitPiece(r, "Pillar", Vector3.new(foot.Size.X, top - bottom, foot.Size.Z), CFrame.new(pillar.Position.X, (top + bottom) / 2, pillar.Position.Z) * yaw(foot.CFrame))
					hide(pillar)
					for _, p in ipairs({ base, cap }) do
						if p then
							taken[p] = true
							takeAway(r, p)
						end
					end
					n.pillars += 1
				end
			end
		end
	end

	-- 3. Coffins: a kit coffin where each stood, standing on the floor, turned the same way, its head toward the end
	-- its crosses lie at. Its lid (the askew one too: the kit's coffin has its own lid, closed) and crosses go with it.
	if need("Coffin", "coffins") then
		for _, r in ipairs(rooms) do
			local coffins = named(r.decor, "Coffin")
			-- Each lid and cross belongs to the nearest coffin in reach.
			local function belong(name: string, reach: number): { [BasePart]: { BasePart } }
				local out = {}
				for _, p in ipairs(named(r.decor, name)) do
					local best = nearest(coffins, p.Position, reach, {})
					if best then
						out[best] = out[best] or {}
						table.insert(out[best], p)
					end
				end
				return out
			end
			local lids, crosses = belong("Lid", SET.lidReach), belong("Cross", SET.crossReach)
			for _, coffin in ipairs(coffins) do
				local cf = coffin.CFrame
				-- (Only crosses lying on this coffin: one on a wall or an altar nearby is left alone.)
				local own = {}
				for _, p in ipairs(crosses[coffin] or {}) do
					local rel = cf:PointToObjectSpace(p.Position)
					if math.abs(rel.X) <= coffin.Size.X / 2 + SET.crossEdge and math.abs(rel.Z) <= coffin.Size.Z / 2 + SET.crossEdge then
						table.insert(own, p)
					end
				end
				crosses[coffin] = own
				local ax = coffin.Size.Z >= coffin.Size.X and cf.LookVector or cf.RightVector
				ax = Vector3.new(ax.X, 0, ax.Z).Unit
				local sum = Vector3.zero
				for _, p in ipairs(crosses[coffin] or {}) do sum += p.Position - cf.Position end
				local head = sum:Dot(ax) >= 0 and ax or -ax
				local s = (kitSrc("Coffin") :: BasePart).Size
				local pos = Vector3.new(cf.X, (box(coffin)).Y + s.Y / 2, cf.Z)
				kitPiece(r, "Coffin", s, CFrame.lookAt(pos, pos + head))
				for _, lid in ipairs(lids[coffin] or {}) do
					local la = lid.Size.Z >= lid.Size.X and lid.CFrame.LookVector or lid.CFrame.RightVector
					if math.abs(la:Dot(ax)) < math.cos(math.rad(10)) then n.askew += 1 end
					takeAway(r, lid)
					n.lids += 1
				end
				for _, p in ipairs(crosses[coffin] or {}) do
					takeAway(r, p)
					n.crosses += 1
				end
				takeAway(r, coffin)
				n.coffins += 1
			end
		end
	end

	-- 4. Bone heaps: bones and skulls lying close together are grouped; a group big enough to read as a heap becomes
	-- one kit bone pile at its middle (bigger heaps a little bigger), turned by where it is, so a rebuild looks the
	-- same. Smaller groups and single bones stay as they are.
	if need("Bones", "bone heaps") then
		for _, r in ipairs(rooms) do
			local bits = named(r.decor, "Bone")
			for _, p in ipairs(named(r.decor, "Skull")) do table.insert(bits, p) end
			-- (Each joins the group of any it's close to: groups of groups.)
			local group = {}
			for i = 1, #bits do group[i] = i end
			local function top(i)
				while group[i] ~= i do i = group[i] end
				return i
			end
			for i = 1, #bits do
				for j = i + 1, #bits do
					if flat(bits[i].Position, bits[j].Position) <= SET.boneGap then group[top(j)] = top(i) end
				end
			end
			local heaps = {}
			for i = 1, #bits do
				local t = top(i)
				heaps[t] = heaps[t] or {}
				table.insert(heaps[t], bits[i])
			end
			for _, heap in pairs(heaps) do
				local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
				for _, p in ipairs(heap) do
					lo, hi = lo:Min(p.Position), hi:Max(p.Position)
				end
				if #heap >= SET.heapMin and hi.X - lo.X <= SET.heapWide and hi.Z - lo.Z <= SET.heapWide then
					local sum, bottom = Vector3.zero, math.huge
					for _, p in ipairs(heap) do
						sum += p.Position
						bottom = math.min(bottom, (box(p)).Y)
					end
					local mid = sum / #heap
					local s = (kitSrc("Bones") :: BasePart).Size * math.min(SET.heapMax, 1 + (#heap - SET.heapMin) * SET.heapGrow)
					local turn = math.rad(SET.heapTurn) * math.sin(mid.X * 0.37 + mid.Z * 0.61)
					kitPiece(r, "Bones", s, CFrame.new(mid.X, bottom + s.Y / 2, mid.Z) * CFrame.Angles(0, turn, 0))
					for _, p in ipairs(heap) do takeAway(r, p) end
					n.heaps += 1
					n.heapParts += #heap
				else
					n.strays += #heap
				end
			end
		end
	end

	-- 5. Braziers and the throne (the boss room's). A kit brazier stands where each brazier did; its fire (a separate
	-- Flame with the light) is left exactly as it is. The kit throne fills the box around the seat and its back,
	-- facing the way the seat does (from the back toward the seat).
	if need("Brazier", "braziers") then
		for _, r in ipairs(rooms) do
			for _, p in ipairs(named(r.decor, "Brazier")) do
				local s = (kitSrc("Brazier") :: BasePart).Size
				kitPiece(r, "Brazier", s, CFrame.new(p.Position.X, (box(p)).Y + s.Y / 2, p.Position.Z) * yaw(p.CFrame))
				takeAway(r, p)
				n.braziers += 1
			end
		end
	end
	if need("Throne", "the throne") then
		for _, r in ipairs(rooms) do
			local seat, rest = named(r.decor, "Throne")[1], named(r.decor, "ThroneBack")[1]
			if r.id == BOSS and seat and rest then
				local lo1, hi1 = box(seat)
				local lo2, hi2 = box(rest)
				local lo, hi = lo1:Min(lo2), hi1:Max(hi2)
				local size, mid = hi - lo, (lo + hi) / 2
				local face = seat.Position - rest.Position
				-- (Square to the room: along X or Z, whichever it's nearer.)
				if math.abs(face.X) > math.abs(face.Z) then
					face = Vector3.new(math.sign(face.X), 0, 0)
					size = Vector3.new(size.Z, size.Y, size.X)
				else
					face = Vector3.new(0, 0, face.Z < 0 and -1 or 1)
				end
				kitPiece(r, "Throne", size, CFrame.lookAt(mid, mid + face))
				takeAway(r, seat)
				takeAway(r, rest)
				n.thrones += 1
			end
		end
	end

	return string.format("wall caps %d (%d pieces), cap corners %d; door posts %d (%d left plain: no PostCap on top); boss pillars %d; "
		.. "coffins %d (lids %d, %d of them askew; crosses %d); bone heaps %d (from %d bones and skulls; %d left plain); "
		.. "braziers %d; throne %d. Plain parts moved to ServerStorage.%s %d, hidden in place %d (undone first: %d put back, %d shown)",
		n.caps, n.capPieces, n.corners, n.posts, n.postsPlain, n.pillars, n.coffins, n.lids, n.askew, n.crosses,
		n.heaps, n.heapParts, n.strays, n.braziers, n.thrones, HELD, n.moved, n.hidden, back, shown)
		.. (#noKit > 0 and "; not in the kit: " .. table.concat(noKit, ", ") or "")
		.. (#missing > 0 and "; rooms not found: " .. table.concat(missing, ", ") or "")
end

-- Puts floor 1 back as it was before the first build: every held part home, every hidden one seen, the kit gone.
function B.undo()
	local back, shown = restore()
	return string.format("%d parts put back from ServerStorage.%s, %d shown again, kit pieces removed", back, HELD, shown)
end

return B
