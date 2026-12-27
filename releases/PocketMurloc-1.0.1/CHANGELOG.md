# Pocket Murloc 1.0.1

**Released:** 27 December 2026
**Game:** World of Warcraft: Forever (Classic, interface 16001)
**Download:** PocketMurloc-1.0.1.zip

A small bug-fix update for 1.0. Your murloc and save carry over; just install over the old version.

## Fixed
- **Tooltip error:** hovering over players and things in the world no longer causes a Lua error ("Secret values are only allowed during untainted execution"). The game now hides some tooltip details from addons. Pocket Murloc skips those details and still adds your friends' "Murloc:" line wherever the game allows it.
- **Same error elsewhere:** your murloc's reactions to murloc targets, rare loot and boss kills are protected the same way, so instances and protected chat can't cause that error either.
- **Pet bubble colours:** the little pet bubble shown while the device is closed now draws your murloc in its real colour and markings. Before, every murloc looked green there. Its egg shows in the egg's colour too.

## Installing
- **CurseForge app:** update as usual.
- **By hand:** replace the `PocketMurloc` folder in `World of Warcraft\_forever_\Interface\AddOns\` with the one in the zip, then restart the game.

## Note
Friends see each other's murlocs only when they run the same version, so ask your guildmates to update too.
