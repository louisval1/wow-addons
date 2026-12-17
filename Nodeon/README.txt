NODEON - WoW Forever addon (Interface 16001)

INSTALL
1. Close WoW.
2. Unzip so you get a folder named "Nodeon" containing Nodeon.toc.
3. Move that folder into:
     World of Warcraft\_forever_\Interface\AddOns\
   (the "_forever_" folder name may differ; use the one your Forever client runs from)
4. Start WoW, click "AddOns" on the character screen, make sure Nodeon is ticked
   (and "Load out of date AddOns" if it shows as out of date).
5. In game type:  /nodeon test   to hear it.

HOW IT DETECTS ORE
Blizzard doesn't let addons read minimap blips. The addon listens to the tooltip instead:
it fires when your mouse is over a Rich Thorium Vein blip on the minimap (with Find Minerals on)
or over the vein itself in the world. Tip: sweep your cursor across the minimap ore dots.

PROXIMITY ALERT (no cursor needed)
It also fires when you come within about 20 yards of the vein, in any direction.
It uses the game's "soft interact" targeting (what gamepads and the Interact key use),
so Nodeon turns these game settings on: SoftTargetInteract=3, SoftTargetInteractArc=2,
SoftTargetInteractRange=20, SoftTargetTooltipInteract=1. Side effects: a small interact
icon/tooltip may show over nearby objects. "/nodeon nearby" turns it off and puts your
original settings back. "/nodeon range <yards>" changes the distance (the game may cap it).

COMMANDS
/nodeon test | list | add <node> | remove <node> | on | off | sound | text
/nodeon nearby | range <yards> | debug | cooldown <seconds> | channel <Master|SFX|Dialog>

CHANGING THE SOUND
Replace Sounds\Nodeon.ogg with your own .ogg (same file name), then fully restart WoW.
