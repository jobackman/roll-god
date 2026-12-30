-- wow-ui-sim Forever 0.1.42 can't resolve UIFrameMetalHorizontal2xC60.
-- Extend the straight part of each matching corner across the missing edge.
local border = RollGodFrame.NineSlice
local function patchEdge(edge, corner)
    if not tostring(edge:GetTexture()):lower():find("uiframemetalhorizontal2xc60", 1, true) then return end
    local left, top, _, bottom, right = corner:GetTexCoord()
    local start = right - (right - left) / 4
    local count = math.ceil(edge:GetWidth() / (corner:GetWidth() / 4))
    local width = edge:GetWidth() / count
    edge:Hide()
    for i = 1, count do
        local tile = border:CreateTexture(nil, edge:GetDrawLayer())
        tile:SetPoint("TOPLEFT", edge, "TOPLEFT", (i - 1) * width, 0)
        tile:SetSize(width, edge:GetHeight())
        tile:SetTexture(corner:GetTexture())
        tile:SetTexCoord(right, start, top, bottom)
        start, right = right, start
    end
end
patchEdge(border.TopEdge, border.TopLeftCorner)
patchEdge(border.BottomEdge, border.BottomLeftCorner)
