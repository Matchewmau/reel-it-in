--!strict
-- Display formatting helpers (client UI + server notifications).

local Format = {}

local SUFFIXES = { "K", "M", "B", "T", "Qa" }

local function withCommas(n: number): string
	local text = tostring(math.floor(n))
	local formatted = text
	while true do
		local replaced, count = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = replaced
		if count == 0 then
			break
		end
	end
	return formatted
end

-- 950 -> "950", 24500 -> "24,500", 1250000 -> "1.25M"
function Format.Number(n: number): string
	if n < 1_000_000 then
		return withCommas(n)
	end
	local index = 0
	local value = n
	while value >= 1000 and index < #SUFFIXES do
		value /= 1000
		index += 1
	end
	return string.format("%.2f%s", value, SUFFIXES[index])
end

-- For narrow buttons: 950 -> "950", 289630 -> "290K", 1250000 -> "1.25M" (exact figures stay on the card).
function Format.Compact(n: number): string
	if n < 10_000 then
		return withCommas(n)
	elseif n < 999_500 then
		return `{math.floor(n / 1000 + 0.5)}K`
	end
	return (string.gsub(Format.Number(math.max(n, 1_000_000)), "%.00(%a)$", "%1"))
end

function Format.Rate(goldPerSec: number): string
	if goldPerSec < 10 then
		return string.format("+%.1f/s", goldPerSec)
	end
	return "+" .. Format.Number(goldPerSec) .. "/s"
end

function Format.Weight(kg: number): string
	if kg < 10 then
		return string.format("%.2fkg", kg)
	elseif kg < 1000 then
		return string.format("%.1fkg", kg)
	end
	return withCommas(kg) .. "kg"
end

function Format.Duration(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return string.format("%dh %dm", s // 3600, (s % 3600) // 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

function Format.Percent(fraction: number): string
	local pct = fraction * 100
	if pct < 1 then
		return string.format("%.2f%%", pct)
	end
	return string.format("%.1f%%", pct)
end

-- Odds disclosure (paid-random-items policy): readable at a glance, so three significant
-- figures with at most two decimals, trailing zeros trimmed; a chance under 0.005% keeps one
-- significant figure so it never reads as 0. Every sheet carries the "rounded figures may not
-- add up to 100%" note, and rare tiers add "1 in N" (UI/CatchOdds).
-- 45 -> "45%", 52.38 -> "52.4%", 4.9076 -> "4.91%", 0.29445 -> "0.29%", 0.0196 -> "0.02%",
-- 0.0021 -> "0.002%". (Was four decimals below the first digit: "0.29445%" crowded the pill.)
function Format.Odds(pct: number): string
	if pct ~= pct or pct <= 0 then
		return "0%"
	end
	local decimals
	if pct < 0.005 then
		decimals = math.clamp(-math.floor(math.log10(pct)), 3, 10)
	else
		decimals = math.clamp(2 - math.floor(math.log10(pct)), 0, 2)
	end
	local text = string.format("%." .. tostring(decimals) .. "f", pct)
	if string.find(text, ".", 1, true) then
		text = string.gsub(text, "0+$", "")
		text = string.gsub(text, "%.$", "")
	end
	return text .. "%"
end

-- A value multiplier with at most two decimals, trailing zeros trimmed (no "x": callers add
-- it where it reads best). 2.5 -> "2.5", 46.25 -> "46.25", 25 -> "25", 1.084 -> "1.08".
function Format.Multiplier(value: number): string
	local text = string.format("%.2f", value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text
end

return Format
