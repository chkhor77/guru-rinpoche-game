# Eight Manifestations Resource
# Each manifestation represents a different aspect of Guru Rinpoche's power
# used for pacifying spirits, solving puzzles, and defending the monastery

# Manifestation types (interchangeable stances)
# 1. COMPASSION - Pacifies wrathful spirits through kindness
# 2. WISDOM - Reveals hidden paths and solves environmental puzzles
# 3. COURAGE - Increases defense and reduces damage taken
# 4. PURIFICATION - Cleanses corruption in a radius
# 5. PROTECTION - Creates a barrier against spirit attacks
# 6. CLARITY - Removes status effects and debuffs
# 7. BLESSING - Increases regeneration and resource gain
# 8. TRANSCENDENCE - Temporary invincibility and spirit control

# Manifestation data structure
# - name: Display name
# - description: Description text
# - effective_against: Array of SpiritArchetype this manifestation is effective against
# - special_ability: Function or description of the special ability
# - sprite_overlay: Name of the overlay sprite for Paper Doll system
# - cooldown: Cooldown time between stance switches

class_name Manifestation extends Resource

enum ManifestationType {
    COMPASSION = 0,
    WISDOM = 1,
    COURAGE = 2,
    PURIFICATION = 3,
    PROTECTION = 4,
    CLARITY = 5,
    BLESSING = 6,
    TRANSCENDENCE = 7
}

# The 8 manifestations with their properties
const ManifestationData: Dictionary = {
    # COMPASSION - Pacifies wrathful spirits through kindness
    0: {
        "name": "COMPASSION",
        "description": "Kindness calms angry hearts",
        "effective_against": [ManifestationType.COMPASSION],  # Actually affects all types
        "special_ability": "Pacify nearby wrathful spirits",
        "sprite_overlay": "compassion_overlay",
        "cooldown": 5.0
    },
    
    # WISDOM - Reveals hidden paths and solves environmental puzzles
    1: {
        "name": "WISDOM",
        "description": "Reveals hidden paths and solves puzzles",
        "effective_against": [ManifestationType.WISDOM],
        "special_ability": "Reveal hidden objects and paths",
        "sprite_overlay": "wisdom_overlay",
        "cooldown": 5.0
    },
    
    # COURAGE - Increases defense and reduces damage taken
    2: {
        "name": "COURAGE",
        "description": " Increases defense and reduces damage taken",
        "effective_against": [ManifestationType.COURAGE],
        "special_ability": "Increase defense and reduce damage taken",
        "sprite_overlay": "courage_overlay",
        "cooldown": 5.0
    },
    
    # PURIFICATION - Cleanses corruption in a radius
    3: {
        "name": "PURIFICATION",
        "description": "Cleanses corruption in a radius",
        "effective_against": [ManifestationType.PURIFICATION],
        "special_ability": "Cleanse corruption in area",
        "sprite_overlay": "purification_overlay",
        "cooldown": 5.0
    },
    
    # PROTECTION - Creates a barrier against spirit attacks
    4: {
        "name": "PROTECTION",
        "description": "Creates a barrier against spirit attacks",
        "effective_against": [ManifestationType.PROTECTION],
        "special_ability": "Create protective barrier",
        "sprite_overlay": "protection_overlay",
        "cooldown": 5.0
    },
    
    # CLARITY - Removes status effects and debuffs
    5: {
        "name": "CLARITY",
        "description": "Removes status effects and debuffs",
        "effective_against": [ManifestationType.CLARITY],
        "special_ability": "Remove all status effects",
        "sprite_overlay": "clarity_overlay",
        "cooldown": 5.0
    },
    
    # BLESSING - Increases regeneration and resource gain
    6: {
        "name": "BLESSING",
        "description": "Increases regeneration and resource gain",
        "effective_against": [ManifestationType.BLESSING],
        "special_ability": "Increase regeneration and resource gain",
        "sprite_overlay": "blessing_overlay",
        "cooldown": 5.0
    },
    
    # TRANSCENDENCE - Temporary invincibility and spirit control
    7: {
        "name": "TRANSCENDENCE",
        "description": "Temporary invincibility and spirit control",
        "effective_against": [ManifestationType.TRANSCENDENCE],
        "special_ability": "Temporary invincibility and control over spirits",
        "sprite_overlay": "transcendence_overlay",
        "cooldown": 10.0
    }
}

# Get manifestation data by type
func get_manifestation(type: int) -> Dictionary:
    return ManifestationData.get(type, {})

func get_manifestation_name(type: int) -> String:
    return ManifestationData.get(type, {}).get("name", "")

func get_manifestation_description(type: int) -> String:
    return ManifestationData.get(type, {}).get("description", "")