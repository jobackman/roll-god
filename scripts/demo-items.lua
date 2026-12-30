-- Screenshot-only item cache for wow-sim, which has no Classic item data.
local info, icon = C_Item.GetItemInfo, C_Item.GetItemIconByID
local names = {[17103] = 'Azuresong Mageblade', [19379] = 'Neltharion’s Tear', [19395] = 'Rejuvenating Gem', [11726] = 'Savage Gladiator Chain',
    [18832] = 'Brutality Blade', [17063] = 'Band of Accuria',
    [18821] = 'Quick Strike Ring', [13505] = 'Runeblade of Baron Rivendare', [13335] = "Deathcharger's Reins"}
local icons = {[17103]=135349, [19379]=134335, [19395]=134334, [11726]=132629, [18832]=135346, [17063]=133345,
    [18821]=133345, [13505]=135277, [13335]=132264,
    [13368]=135641, [2776]=134566, [16709]=134594, [22411]=133123, [12808]=136195, [873]=135146,
    [13373]=133345, [12735]=134414}
C_Item.GetItemInfo = function(id, ...)
    if names[id] then return names[id], '|cnIQ4:|Hitem:' .. id .. '|h[' .. names[id] .. ']|h|r' end
    return info(id, ...)
end
C_Item.GetItemIconByID = function(id) return icons[id] or icon(id) end
