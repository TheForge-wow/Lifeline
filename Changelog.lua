--[[
    Lifeline - Changes shown in the "What's new" window.
    Generated from CHANGELOG.md (newest first).
]]

local _, L = ...

L.CHANGES = {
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
    { version = "1.2.5", title = "Scroll wheel with Shift, Ctrl and Alt", lines = {
        { "h", "Fixes" },
        { "b", "Shift, Ctrl and Alt now work with the scroll wheel (and mouse buttons 6 and up). The game wasn't passing the held modifier along with the wheel, so a binding like Shift + Scroll Up did nothing" },
        { "b", "Changing a scroll wheel binding now works right away, no /reload needed. Before, the wheel kept your previous bindings until you reloaded" },
        { "b", "Spell bindings that use Shift, Ctrl or Alt on a click now cast through a small /cast macro, the same way targeting does" },
        { "t", "/ll debug now also logs scroll-wheel use in the \"last clicks\" list." },
    } },
}
