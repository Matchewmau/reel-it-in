--!strict
-- Server-side guard tunables that belong to no single feature config: request rate limits
-- for read-only remotes and the referral anti-farming gate (audit 2026-12-18, rows P1-4 and
-- SEC-11 in `reports/Reel It In full game audit.md`).

local ServerGuards = {}

-- Minimum seconds between requests, per player (RateLimiter). These remotes were the only
-- handlers without a limit (SEC-11). Each is well under what the client really sends:
-- ClientState polls GetState once a second until the first snapshot arrives, the
-- Leaderboards window fetches GetBestCatches once on open, and Teleport is one tap.
ServerGuards.RateLimits = {
	GetState = 0.5, -- builds the full snapshot (Index view over every species)
	GetBestCatches = 0.5,
	Teleport = 0.25, -- covers the failure paths; a successful trip also starts Travel.Cooldown
}

-- Friend Referral anti-farming (P1-4 / ECO-9). The invitee's own reward still pays on their
-- first catch (it goes to the new account, so an alt gains its farmer nothing). The
-- INVITER's credit (Gold plus a Starlight Roe, up to Social.Referral.MaxInviterRewards
-- times) waits until the invitee has landed `InviterCreditCatches` fish.
--
-- Why progress and not Player.AccountAge: referrals exist to bring in new players, and a
-- friend invited to Roblox for this game has a brand-new account, so an age gate would
-- refuse exactly the referrals the system is for. A catch count costs a real player
-- nothing extra (25 catches is about 8-12 minutes of fishing, inside one first session;
-- CLAUDE.md puts a typical session at 17-35 min), while an alt farmer now has to play the
-- reel minigame 25 times per alt instead of once. Placeholder until live data shows how
-- far referred players get.
ServerGuards.Referral = {
	InviterCreditCatches = 25,
	-- After a failed inviter credit (DataStore error), the next attempt waits this long.
	CreditRetrySeconds = 60,
}

return ServerGuards
