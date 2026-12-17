--[[
    Lifeline - Changes shown in the "What's new" window.
    Generated from CHANGELOG.md (newest first).
]]

local _, L = ...

L.CHANGES = {
    { version = "1.3.1", title = "Mana text and fixes", lines = {
        { "h", "New" },
        { "b", "Mana as a number on the power bar (Appearance > Bars & Text > Mana text): current, percent, or current / max, optionally only on mana users" },
        { "h", "Fixes" },
        { "b", "Smart resurrection didn't work on players who had released (ghosts); the click cast the heal instead" },
        { "b", "A \"script ran too long\" error could appear right after combat in 20-40 player raids. Buff and debuff icons are now updated a few frames at a time" },
    } },
    { version = "1.3.0", title = "Layouts", lines = {
        { "h", "New" },
        { "b", "Layouts (Layout > Layouts): keep separate frame setups (position, scale, size, arrangement, raid groups shown, pet placement and optionally their own buff indicators) and switch between them automatically for solo, party, raid sizes and battlegrounds, or by hand with /ll layout <name>" },
        { "b", "Raid groups shown: untick raid groups you don't want to see, like the bench in groups 6-8" },
        { "b", "Debuff indicator (Auras > Debuff Indicators): show the debuffs you cast on a player, like Weakened Soul from your own Power Word: Shield, without turning on the whole debuff row. Works in combat" },
        { "b", "Pet settings have their own tab (Layout > Pet Frames), and pets can go in their own movable frame with their own direction and pets per column. Move it with Unlock Frames, like Tank Frames" },
        { "h", "Fixes" },
        { "b", "For players sorting by role (or grouping the raid by class), changing frame width, height and other layout settings did nothing and caused a Lua error" },
        { "b", "Clicking a party member's frame now targets them at any distance or in another zone, like Blizzard's frames (handy for summons). Shift/Ctrl/Alt + click targeting still only reaches nearby players. Hover a Target binding on the Click-Casting tab for a reminder" },
        { "b", "When a ready check ended, every frame showed a red X. Ready players now keep their check mark, and only players who weren't ready or didn't answer get the X" },
        { "b", "In the raid preview, pet frames could sit far below the player frames when using separate layouts by raid size" },
        { "b", "The preview's 25-player button is now 20, matching the 11-20 raid layout" },
        { "h", "Performance" },
        { "b", "Even less memory churn: learning buff IDs (like Prayer of Mending's) now only looks up the spells your indicators use" },
    } },
    { version = "1.2.9", title = "Much less memory churn in raids", lines = {
        { "h", "Performance" },
        { "b", "Much less memory churn, especially in raids: Lifeline now creates about a quarter of the throwaway memory 1.2.7 did, so the game has far less to clean up (fewer stutters)" },
        { "b", "Buff indicator positions are worked out once instead of on every buff change. This was the biggest source of throwaway memory" },
        { "b", "\"Missing buff\" reminders look up buffs far less often, and never while they can't be shown (in combat)" },
        { "b", "The drinking banner checks at most once a second" },
        { "b", "Buff icons are handed between frames the same careful way VuhDo does it, and only re-pointed when needed" },
        { "h", "New tools" },
        { "b", "New /ll stress: fills the screen with 40 test frames and simulates a busy raid, so you can see how Lifeline performs without a raid. Pair it with /ll perf" },
        { "b", "/ll perf now shows how much memory each part of Lifeline creates, with a breakdown of the buff update" },
    } },
    { version = "1.2.8", title = "Smoother raids and buff indicator fixes", lines = {
        { "h", "Performance" },
        { "b", "Smoother in big raids: Lifeline now creates almost no throwaway memory during updates, so the game has far less to clean up (fewer stutters, especially on Linux / Wine)" },
        { "b", "Frames refresh once after a burst of group changes instead of on every change" },
        { "b", "Lighter updates when a player's combat or dead state changes" },
        { "b", "Range checks run twice a second instead of four times" },
        { "b", "Learning buff IDs by name does much less work" },
        { "b", "New option: Auras > Look > \"Cooldown sweep on icons\". Turn it off to make the frames cheaper to draw" },
        { "b", "New /ll perf: type it before a pull and again after, for a copyable report of how much time and memory Lifeline used. Handy for bug reports" },
        { "h", "Fixes" },
        { "b", "Fixed buff indicators (Renew, Power Word: Shield, Prayer of Mending...) disappearing until a /reload after learning a new spell rank" },
        { "b", "Buff icons also refresh after loading screens, group changes and every fight, in case the game lost track of them" },
    } },
    { version = "1.2.7", title = "Prayer of Mending and summon icon fixes", lines = {
        { "b", "Fixed Prayer of Mending not showing as a buff indicator. Buff indicators now also learn a buff's ID by its name, so buffs WoW Forever gives an unusual ID still show (Inspiration, Ancestral Fortitude, Divine Aegis and Grace work as indicators too)" },
        { "b", "Fixed the summon icon (blue swirl) staying on a frame after a summon was accepted, declined or never happened. It now only shows while a summon is waiting" },
        { "b", "/ll debug now shows your summon status and the buff IDs Lifeline has learned" },
    } },
    { version = "1.2.6", title = "Keyboard keys and MMO mice in Click-Casting", lines = {
        { "h", "Click-Casting tabs" },
        { "b", "Click-Casting now has two tabs: Mouse (your normal click-casting) and MMO Mouse & Keys" },
        { "h", "Keyboard keys" },
        { "b", "Bind keyboard keys to your frames: click \"Press a key...\" on the MMO Mouse & Keys tab and press the key you want" },
        { "b", "Keys work with Shift, Ctrl and Alt, just like mouse buttons" },
        { "b", "Keys only take over while your cursor is on a Lifeline frame; everywhere else they do their normal job" },
        { "b", "Keys can cast spells, run macros, target or set focus (the game only opens the unit menu from a real click)" },
        { "h", "MMO mice" },
        { "b", "New \"Quick set: MMO mice only\": adds the 12 side buttons of MMO mice like the Razer Naga and Corsair Scimitar in one go, after you confirm. Pick Numpad keys (the usual default) or the number row (1-0, -, =)" },
        { "b", "New optional \"Shift + Numpad fix\": Windows turns Shift + Numpad keys into arrow keys (Shift + Num 2 made you walk backwards). With this on, Shift + Numpad bindings work over your frames. It takes over the arrow keys, Home, End, Page Up, Page Down and Insert while your cursor is on a frame" },
        { "b", "Shift + Num 5 is grayed out, since Windows never sends it to the game" },
        { "h", "Also" },
        { "b", "Presets and profile import/export now include your keys" },
        { "b", "The scroll wheel keeps zooming the camera over your frames unless you've bound it" },
    } },
}
