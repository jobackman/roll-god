-- Run from the repository root with lua5.1 scripts/award-requirements.lua.
local rules = dofile("src/guild/AwardRules.lua")
local titles = {}
for _, rule in ipairs(rules.titles) do titles[rule.id] = true end

print("| Award | Type | When | Requirements |")
print("| --- | --- | --- | --- |")
for _, rule in ipairs(rules.regular) do
    local requirement = rules.tip(rule)
    local today = rules.tip(rule, "today")
    if today ~= requirement then requirement = "Today: " .. today .. " This Week / All Time: " .. requirement end
    print(("| %s | %s | All periods | %s |"):format(rule.title, titles[rule.id] and "Title" or "Award", requirement))
end
for _, rule in ipairs(rules.stories) do
    print(("| %s | Roll story | This Week | %s |"):format(rule.title, rules.tip(rule, "week")))
end
