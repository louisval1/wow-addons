Dotkeeper 0.1.0-dev1 for World of Warcraft: Forever

One key for your rotation. Each skill can have a built-in cooldown, so a DoT such as
Serpent Sting is not cast again on the same target before it has run its full length.

INSTALL
Copy the Dotkeeper folder into World of Warcraft\_forever_\Interface\AddOns\ and restart the game.

USE
1. Type /dot.
2. Drag skills in from your spellbook, highest priority first.
3. Set each built-in cooldown in seconds. DoTs are filled in from their tooltip when possible.
   A skill with 0 is a filler: it is cast while the others wait.
4. Click "Choose a key" and press the key you want. Tap it to fight.

Each skill is one of:
  Rotation          waits out its built-in cooldown before it is cast again
  Once per target   cast one time on each new target, such as Hunter's Mark
  Whenever ready    tried on about half of your presses, for long cooldowns such as Rapid Fire

HOW THE COOLDOWN WORKS
Addons can't let a key read a clock in combat. Dotkeeper instead works out an order of casts
that can't be finished before the cooldown has passed, because every cast takes at least its
global cooldown or cast time. The game only moves to the next cast after the last one succeeds,
so how fast you press does not matter. If you stop pressing, the DoT comes back later, not sooner.

LIMITS
- A new target starts the order from the top. Going back to an enemy that still has your DoT
  casts it again.
- A resisted DoT waits for its next turn. "Shift starts over" lets you restart by hand.
- An effect that makes casts faster during a fight can bring a DoT back early.
- A skill you can't cast, for example with too little mana, holds the order until you can.

COMMANDS
/dot         open the window
/dot bar     show or hide the small bar
/dot check   shortest time measured between two casts of each skill on one target
/dot macro   print the macro your key runs
