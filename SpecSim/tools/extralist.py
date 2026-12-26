"""Raid buffs and boss debuffs outside the standard characters' own set, which the addon offers as
choices that are off until ticked: (group, where it goes in a request, key, value, name)."""
# Not offered: Mana Tide Totem, Power Infusion and Innervate. They are cast on you at a moment in
# the fight, which the addon's engine has no part for yet.
EXTRAS = [
    ("buffs", "party", "leaderOfThePack", True, "Leader of the Pack"),
    ("buffs", "party", "trueshotAura", True, "Trueshot Aura"),
    ("buffs", "party", "moonkinAura", True, "Moonkin Aura"),
    ("buffs", "party", "windfuryTotem", True, "Windfury Totem"),
    ("buffs", "party", "flametongueTotem", True, "Flametongue Totem"),
    ("buffs", "party", "bloodPact", True, "Blood Pact"),
    ("buffs", "party", "devotionAura", True, "Devotion Aura"),
    ("buffs", "party", "atieshDruid", 1, "Atiesh aura (Druid)"),
    ("buffs", "party", "atieshMage", 1, "Atiesh aura (Mage)"),
    ("buffs", "party", "atieshPriest", 1, "Atiesh aura (Priest)"),
    ("buffs", "party", "atieshWarlock", 1, "Atiesh aura (Warlock)"),
    ("buffs", "party", "darkInspiration", 5, "Dark Inspiration"),
    ("buffs", "raid", "prayerOfFortitude", True, "Prayer of Fortitude"),
    ("debuffs", "debuffs", "curseOfElements", True, "Curse of the Elements"),
    ("debuffs", "debuffs", "giftOfArthas", True, "Gift of Arthas"),
    ("debuffs", "debuffs", "judgementOfTheCrusader", True, "Judgement of the Crusader"),
    ("debuffs", "debuffs", "judgementOfLight", True, "Judgement of Light"),
    ("debuffs", "debuffs", "insectSwarm", True, "Insect Swarm"),
    ("debuffs", "debuffs", "scorpidSting", True, "Scorpid Sting"),
    ("debuffs", "debuffs", "thunderClap", True, "Thunder Clap"),
    ("debuffs", "debuffs", "demoralizingShout", True, "Demoralizing Shout"),
    ("debuffs", "debuffs", "demoralizingRoar", True, "Demoralizing Roar"),
]

# auras that do not add up with each other where they give a build the same thing
ONE_OF = [("leaderOfThePack", "moonkinAura")]


def put(request, where, key, value):
    """Switch one of them on in a request."""
    raid = request["raid"]
    party = raid["parties"][0]
    holder = {"raid": raid.setdefault("buffs", {}), "party": party.setdefault("buffs", {}),
              "player": party["players"][0].setdefault("buffs", {}), "debuffs": raid.setdefault("debuffs", {})}[where]
    holder[key] = value
    return request
