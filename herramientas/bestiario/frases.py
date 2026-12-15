"""Diccionario de frases del bestiario (clave: frase inglesa con números sustituidos por {1}, {2}...,
valor: traducción con los mismos marcadores). Solo las criaturas con "es": true usan estas frases."""

ATQ = {
    "ATQ:with Advantage if the target is Grappled by the bugbear": "con ventaja si el osgo tiene agarrado al objetivo",
    "ATQ:with Advantage if the target is Grappled by the mimic": "con ventaja si el mímico tiene agarrado al objetivo",
}

FRASES = {
 # --- cierres de daño
 "{1}.": "{1}.",
 "{1} plus {2}.": "{1} más {2}.",
 "{1} Piercing damage.": "{1}.",
 "{1} plus {2} Necrotic damage.": "{1} más {2}.",
 "{1} plus {2}, and the target has the Poisoned condition until the start of the assassin’s next turn.":
    "{1} más {2}, y el objetivo tiene la condición de envenenado hasta el comienzo del próximo turno del asesino.",
 "{1} plus {2}, and the target has the Poisoned condition until the start of the wyvern’s next turn.":
    "{1} más {2}, y el objetivo tiene la condición de envenenado hasta el comienzo del próximo turno del guiverno.",
 "{1}, and the next attack roll made against the target before the start of the worg’s next turn has Advantage.":
    "{1}, y la próxima tirada de ataque contra el objetivo antes del comienzo del próximo turno del huargo tiene ventaja.",
 "{1}, and the pirate has Advantage on the next attack roll it makes before the end of this turn.":
    "{1}, y el pirata tiene ventaja en la próxima tirada de ataque que haga antes del final de este turno.",
 "{1}, and the target has the Frightened condition until the start of the ghost’s next turn.":
    "{1}, y el objetivo tiene la condición de asustado hasta el comienzo del próximo turno del fantasma.",
 "{1}, and the target has the Poisoned condition until the start of the quasit’s next turn.":
    "{1}, y el objetivo tiene la condición de envenenado hasta el comienzo del próximo turno del quasit.",
 "{1}, and the target is engulfed.": "{1}, y el objetivo queda engullido.",
 "{1}, and the target’s Hit Point maximum decreases by an amount equal to the damage taken.":
    "{1}, y el máximo de puntos de golpe del objetivo disminuye en una cantidad igual al daño sufrido.",
 "{1}, and the target’s Strength score decreases by {2}.": "{1}, y la puntuación de Fuerza del objetivo disminuye en {2}.",
 "{1}, plus {2} if the attack roll had Advantage.": "{1}, más {2} si la tirada de ataque tenía ventaja.",
 "{1}—or {2} if the target is Grappled by the mimic—plus {3}.": "{1} (o {2} si el mímico tiene agarrado al objetivo) más {3}.",
 "Half damage.": "la mitad del daño.",
 "Half damage, and the target moves to an unoccupied space within {1} feet of the cube.":
    "la mitad del daño, y el objetivo se mueve a un espacio desocupado a {1} pies o menos del cubo.",

 # --- zonas
 "each creature in a {2}-foot Cone.": "cada criatura en un cono de {2} pies.",
 "each creature in a {2}-foot Cone that can see the ghost and isn’t an Undead.":
    "cada criatura en un cono de {2} pies que pueda ver al fantasma y no sea un no muerto.",
 "each creature in a {2}-foot Emanation originating from the dretch.": "cada criatura en una emanación de {2} pies que parte del dretch.",
 "any creature that starts its turn in a {2}-foot Emanation originating from the ghast.":
    "cualquier criatura que empiece su turno en una emanación de {2} pies que parte del ghast.",
 "each Humanoid and Giant in a {2}-foot Emanation originating from the harpy when the song starts.":
    "cada humanoide y gigante en una emanación de {2} pies que parte de la arpía cuando empieza el canto.",
 "each creature in a {2}-foot-long, {3}-footwide Line.": "cada criatura en una línea de {2} pies de largo y {3} pies de ancho.",
 "each creature whose space the cube enters for the first time during this move.":
    "cada criatura en cuyo espacio entre el cubo por primera vez durante este movimiento.",
 "one creature within {2} feet.": "una criatura a {2} pies o menos.",
 "one creature within {2} feet that is willing or that has the Grappled, Incapacitated, or Restrained condition.":
    "una criatura a {2} pies o menos que esté dispuesta o que tenga la condición de agarrado, incapacitado o apresado.",
 "one creature within {2} feet that the gladiator can see.": "una criatura a {2} pies o menos que el gladiador pueda ver.",
 "one creature the mummy can see within {2} feet.": "una criatura que la momia pueda ver a {2} pies o menos.",
 "one creature the pirate can see within {2} feet.": "una criatura que el pirata pueda ver a {2} pies o menos.",
 "one creature the spider can see within {2} feet.": "una criatura que la araña pueda ver a {2} pies o menos.",
 "one Humanoid the ghost can see within {2} feet.": "un humanoide que el fantasma pueda ver a {2} pies o menos.",
 "one Medium or smaller creature the bugbear can see within {2} feet.":
    "una criatura Mediana o más pequeña que el osgo pueda ver a {2} pies o menos.",

 # --- ataque múltiple y acciones sencillas
 "The ape makes two Fist attacks.": "El simio hace dos ataques de Puño.",
 "The archmage makes four Arcane Burst attacks.": "El archimago hace cuatro ataques de Estallido arcano.",
 "The assassin makes three attacks, using Shortsword or Light Crossbow in any combination.":
    "El asesino hace tres ataques, usando Espada corta o Ballesta ligera en cualquier combinación.",
 "The bandit makes two attacks, using Scimitar and Pistol in any combination.":
    "El bandido hace dos ataques, usando Cimitarra y Pistola en cualquier combinación.",
 "The bear makes one Bite attack and one Claw attack.": "El oso hace un ataque de Mordisco y un ataque de Garra.",
 "The bear makes two Rend attacks.": "El oso hace dos ataques de Desgarrar.",
 "The bugbear makes two Javelin or Morningstar attacks.": "El osgo hace dos ataques de Jabalina o de Lucero del alba.",
 "The dragon makes three Rend attacks.": "El dragón hace tres ataques de Desgarrar.",
 "The druid makes two attacks, using Vine Staff or Verdant Wisp in any combination.":
    "El druida hace dos ataques, usando Bastón de enredadera o Voluta verdeante en cualquier combinación.",
 "The eagle makes two Rend attacks.": "El águila hace dos ataques de Desgarrar.",
 "The gargoyle makes two Claw attacks.": "La gárgola hace dos ataques de Garra.",
 "The ghost makes two Withering Touch attacks.": "El fantasma hace dos ataques de Toque marchitante.",
 "The ghoul makes two Bite attacks.": "El necrófago hace dos ataques de Mordisco.",
 "The gladiator makes three Spear attacks.": "El gladiador hace tres ataques de Lanza.",
 "The goblin makes two attacks, using Scimitar or Shortbow in any combination.":
    "El trasgo hace dos ataques, usando Cimitarra o Arco corto en cualquier combinación.",
 "The guard makes two attacks, using Javelin or Longsword in any combination.":
    "El guardia hace dos ataques, usando Jabalina o Espada larga en cualquier combinación.",
 "The hobgoblin makes two attacks, using Greatsword or Longbow in any combination.":
    "El hobgoblin hace dos ataques, usando Mandoble o Arco largo en cualquier combinación.",
 "The hound makes two Bite attacks.": "El perro hace dos ataques de Mordisco.",
 "The knight makes two attacks, using Greatsword or Heavy Crossbow in any combination.":
    "El caballero hace dos ataques, usando Mandoble o Ballesta pesada en cualquier combinación.",
 "The lion makes two Rend attacks.": "El león hace dos ataques de Desgarrar.",
 "The mage makes three Arcane Burst attacks.": "El mago hace tres ataques de Estallido arcano.",
 "The manticore makes three attacks, using Rend or Tail Spike in any combination.":
    "La mantícora hace tres ataques, usando Desgarrar o Púa de cola en cualquier combinación.",
 "The mummy makes two Rotting Fist attacks and uses Dreadful Glare.":
    "La momia hace dos ataques de Puño putrefacto y usa Mirada espantosa.",
 "The owlbear makes two Rend attacks.": "El oso lechuza hace dos ataques de Desgarrar.",
 "The pirate makes three attacks, using Rapier or Pistol in any combination.":
    "El pirata hace tres ataques, usando Estoque o Pistola en cualquier combinación.",
 "The pirate makes two Dagger attacks.": "El pirata hace dos ataques de Daga.",
 "The priest makes two attacks, using Mace or Radiant Flame in any combination.":
    "El sacerdote hace dos ataques, usando Maza o Llama radiante en cualquier combinación.",
 "The scout makes two attacks, using Shortsword and Longbow in any combination.":
    "El explorador hace dos ataques, usando Espada corta y Arco largo en cualquier combinación.",
 "The tough makes two attacks, using Warhammer or Heavy Crossbow in any combination.":
    "El matón hace dos ataques, usando Martillo de guerra o Ballesta pesada en cualquier combinación.",
 "The troll makes three Rend attacks.": "El trol hace tres ataques de Desgarrar.",
 "The vampire makes two Claw attacks and uses Bite.": "El vampiro hace dos ataques de Garra y usa Mordisco.",
 "The warrior makes two Greatsword or Heavy Crossbow attacks.": "El guerrero hace dos ataques de Mandoble o de Ballesta pesada.",
 "The wight makes two attacks, using Necrotic Sword or Necrotic Bow in any combination.":
    "El tumulario hace dos ataques, usando Espada necrótica o Arco necrótico en cualquier combinación.",
 "The wyvern makes one Bite attack and one Sting attack.": "El guiverno hace un ataque de Mordisco y un ataque de Aguijón.",
 "It can replace one attack with a use of Enthralling Panache.": "Puede sustituir un ataque por un uso de Garbo cautivador.",
 "It can replace one attack with a use of Life Drain.": "Puede sustituir un ataque por un uso de Drenar vida.",
 "It can replace one attack with a use of Roar.": "Puede sustituir un ataque por un uso de Rugido.",
 "It can replace one attack with a use of Shield Bash.": "Puede sustituir un ataque por un uso de Golpe de escudo.",
 "The assassin takes the Dash, Disengage, or Hide action.": "El asesino realiza la acción de Correr, Destrabarse o Esconderse.",
 "The goblin takes the Disengage or Hide action.": "El trasgo realiza la acción de Destrabarse o Esconderse.",
 "The panther takes the Disengage or Hide action.": "La pantera realiza la acción de Destrabarse o Esconderse.",
 "The spy takes the Dash, Disengage, or Hide action.": "El espía realiza la acción de Correr, Destrabarse o Esconderse.",
 "The tiger takes the Disengage or Hide action.": "El tigre realiza la acción de Destrabarse o Esconderse.",
 "The vampire takes the Dash or Disengage action.": "El vampiro realiza la acción de Correr o Destrabarse.",

 # --- reacciones
 "Trigger: A creature the goblin can see makes an attack roll against it.":
    "Desencadenante: una criatura que el trasgo puede ver hace una tirada de ataque contra él.",
 "Response: The goblin chooses a Small or Medium ally within {1} feet of itself.":
    "Respuesta: el trasgo elige a un aliado Pequeño o Mediano a {1} pies o menos de él.",
 "The goblin and that ally swap places, and the ally becomes the target of the attack instead.":
    "El trasgo y ese aliado intercambian sus posiciones, y el aliado pasa a ser el objetivo del ataque.",
 "Trigger: The bandit is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el bandido es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Trigger: The gladiator is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el gladiador es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Trigger: The knight is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el caballero es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Trigger: The noble is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el noble es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Trigger: The pirate is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el pirata es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Trigger: The warrior is hit by a melee attack roll while holding a weapon.":
    "Desencadenante: el guerrero es alcanzado por una tirada de ataque cuerpo a cuerpo mientras empuña un arma.",
 "Response: The bandit adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el bandido suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "Response: The gladiator adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el gladiador suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "Response: The knight adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el caballero suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "Response: The noble adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el noble suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "Response: The pirate adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el pirata suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "Response: The warrior adds {1} to its AC against that attack, possibly causing it to miss.":
    "Respuesta: el guerrero suma {1} a su CA contra ese ataque, lo que puede hacer que falle.",
 "On a miss, the pirate makes one Rapier attack against the triggering creature if within range.":
    "Si el ataque falla, el pirata hace un ataque de Estoque contra la criatura que lo desencadenó, si está a su alcance.",
 "The archmage casts Counterspell or Shield in response to the spell’s trigger, using the same spellcasting ability as Spellcasting.":
    "El archimago lanza Contraconjuro o Escudo en respuesta al desencadenante del conjuro, usando la misma aptitud mágica que Lanzamiento de conjuros.",
 "The mage casts Counterspell or Shield in response to the spell’s trigger, using the same spellcasting ability as Spellcasting.":
    "El mago lanza Contraconjuro o Escudo en respuesta al desencadenante del conjuro, usando la misma aptitud mágica que Lanzamiento de conjuros.",

 # --- rasgos generales
 "The archmage has Advantage on saving throws against spells and other magical effects.":
    "El archimago tiene ventaja en las salvaciones contra conjuros y otros efectos mágicos.",
 "The imp has Advantage on saving throws against spells and other magical effects.":
    "El diablillo tiene ventaja en las salvaciones contra conjuros y otros efectos mágicos.",
 "The quasit has Advantage on saving throws against spells and other magical effects.":
    "El quasit tiene ventaja en las salvaciones contra conjuros y otros efectos mágicos.",
 "The commoner has proficiency in one skill of the GM’s choice and has Advantage whenever it makes an ability check using that skill.":
    "El plebeyo tiene competencia en una habilidad a elección del DJ y tiene ventaja siempre que hace una prueba de característica con esa habilidad.",
 "The crocodile can hold its breath for {1} hour.": "El cocodrilo puede contener la respiración durante {1} hora.",
 "The dragon can breathe air and water.": "El dragón puede respirar aire y agua.",
 "The dragon can move across and climb icy surfaces without needing to make an ability check.":
    "El dragón puede moverse y trepar por superficies heladas sin necesidad de hacer una prueba de característica.",
 "Additionally, Difficult Terrain composed of ice or snow doesn’t cost it extra movement.":
    "Además, el terreno difícil de hielo o nieve no le cuesta movimiento adicional.",
 "The gargoyle doesn’t provoke an Opportunity Attack when it flies out of an enemy’s reach.":
    "La gárgola no provoca un ataque de oportunidad cuando vuela fuera del alcance de un enemigo.",
 "The rat doesn’t provoke an Opportunity Attack when it moves out of an enemy’s reach.":
    "La rata no provoca un ataque de oportunidad cuando sale del alcance de un enemigo.",
 "The hobgoblin has Advantage on an attack roll against a creature if at least one of the hobgoblin’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El hobgoblin tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del hobgoblin está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The hound has Advantage on an attack roll against a creature if at least one of the hound’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El perro tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del perro está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The kobold has Advantage on an attack roll against a creature if at least one of the kobold’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El kobold tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del kobold está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The lion has Advantage on an attack roll against a creature if at least one of the lion’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El león tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del león está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The rat has Advantage on an attack roll against a creature if at least one of the rat’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "La rata tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado de la rata está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The tough has Advantage on an attack roll against a creature if at least one of the tough’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El matón tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del matón está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The warrior has Advantage on an attack roll against a creature if at least one of the warrior’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El guerrero tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del guerrero está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The wolf has Advantage on an attack roll against a creature if at least one of the wolf’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El lobo tiene ventaja en una tirada de ataque contra una criatura si al menos un aliado del lobo está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "The wolf has Advantage on attack rolls against a creature if at least one of the wolf’s allies is within {1} feet of the creature and the ally doesn’t have the Incapacitated condition.":
    "El lobo tiene ventaja en las tiradas de ataque contra una criatura si al menos un aliado del lobo está a {1} pies o menos de ella y no tiene la condición de incapacitado.",
 "While in a {1}-foot Emanation originating from the hobgoblin, the hobgoblin and its allies have Advantage on attack rolls and saving throws, provided the hobgoblin doesn’t have the Incapacitated condition.":
    "Mientras estén en una emanación de {1} pies que parte del hobgoblin, el hobgoblin y sus aliados tienen ventaja en las tiradas de ataque y las salvaciones, siempre que el hobgoblin no tenga la condición de incapacitado.",
 "While in sunlight, it has Disadvantage on attack rolls and ability checks.":
    "Mientras está bajo la luz del sol, tiene desventaja en las tiradas de ataque y las pruebas de característica.",
 "While in sunlight, the kobold has Disadvantage on ability checks and attack rolls.":
    "Mientras está bajo la luz del sol, el kobold tiene desventaja en las pruebas de característica y las tiradas de ataque.",
 "While in sunlight, the specter has Disadvantage on ability checks and attack rolls.":
    "Mientras está bajo la luz del sol, el espectro tiene desventaja en las pruebas de característica y las tiradas de ataque.",
 "While in sunlight, the wight has Disadvantage on ability checks and attack rolls.":
    "Mientras está bajo la luz del sol, el tumulario tiene desventaja en las pruebas de característica y las tiradas de ataque.",
 "While in sunlight, the wraith has Disadvantage on ability checks and attack rolls.":
    "Mientras está bajo la luz del sol, la aparición tiene desventaja en las pruebas de característica y las tiradas de ataque.",
 "While in sunlight, the shadow has Disadvantage on D20 Tests.":
    "Mientras está bajo la luz del sol, la sombra tiene desventaja en las pruebas de D20.",
 "While in Dim Light or Darkness, the shadow takes the Hide action.":
    "Mientras está en penumbra u oscuridad, la sombra realiza la acción de Esconderse.",
 "The shadow can move through a space as narrow as {1} inch without expending extra movement to do so.":
    "La sombra puede moverse por un espacio de apenas {1} pulgada de ancho sin gastar movimiento adicional.",
 "While Bloodied, the berserker has Advantage on attack rolls and saving throws.":
    "Mientras está malherido, el berserker tiene ventaja en las tiradas de ataque y las salvaciones.",
 "While Bloodied, the boar has Advantage on attack rolls.": "Mientras está malherido, el jabalí tiene ventaja en las tiradas de ataque.",
 "The bugbear needn’t spend extra movement to move a creature it is grappling.":
    "El osgo no gasta movimiento adicional para mover a una criatura que tiene agarrada.",
 "The spider can climb difficult surfaces, including along ceilings, without needing to make an ability check.":
    "La araña puede trepar por superficies difíciles, incluso por los techos, sin necesidad de hacer una prueba de característica.",
 "The vampire can climb difficult surfaces, including along ceilings, without needing to make an ability check.":
    "El vampiro puede trepar por superficies difíciles, incluso por los techos, sin necesidad de hacer una prueba de característica.",
 "The spider ignores movement restrictions caused by webs, and it knows the location of any other creature in contact with the same web.":
    "La araña ignora las restricciones de movimiento causadas por telarañas y conoce la ubicación de cualquier otra criatura en contacto con la misma telaraña.",
 "The troll regains {1} Hit Points at the start of each of its turns.": "El trol recupera {1} puntos de golpe al comienzo de cada uno de sus turnos.",
 "If the troll takes Acid or Fire damage, this trait doesn’t function on the troll’s next turn.":
    "Si el trol sufre daño de ácido o de fuego, este rasgo no funciona en el siguiente turno del trol.",
 "The troll dies only if it starts its turn with {1} Hit Points and doesn’t regenerate.":
    "El trol solo muere si empieza su turno con {1} puntos de golpe y no se regenera.",
 "If the troll ends any turn Bloodied and took {1}+ Slashing damage during that turn, one of the troll’s limbs is severed, falls into the troll’s space, and becomes a Troll Limb.":
    "Si el trol termina un turno malherido y sufrió {1} o más de daño cortante durante ese turno, una de sus extremidades se corta, cae en el espacio del trol y se convierte en un Miembro de trol.",
 "The troll has {1} Exhaustion level for each missing limb, and it grows replacement limbs the next time it regains Hit Points.":
    "El trol tiene {1} nivel de agotamiento por cada extremidad que le falte, y le crecen extremidades nuevas la próxima vez que recupera puntos de golpe.",
 "The limb acts immediately after the troll’s turn.": "El miembro actúa inmediatamente después del turno del trol.",
 "The troll moves up to half its Speed straight toward an enemy it can see.":
    "El trol se mueve hasta la mitad de su Velocidad en línea recta hacia un enemigo que pueda ver.",
 "Immediately after dealing damage to a creature that is already Bloodied, the gnoll moves up to half its Speed, and it makes one Rend attack.":
    "Inmediatamente después de infligir daño a una criatura que ya esté malherida, el gnoll se mueve hasta la mitad de su Velocidad y hace un ataque de Desgarrar.",
 "If damage reduces the zombie to {1} Hit Points, it makes a Constitution saving throw (DC {2} plus the damage taken) unless the damage is Radiant or from a Critical Hit.":
    "Si el daño reduce al zombi a {1} puntos de golpe, hace una salvación de Constitución (CD {2} más el daño sufrido), salvo que el daño sea radiante o proceda de un golpe crítico.",
 "On a successful save, the zombie drops to {1} Hit Point instead.": "Si tiene éxito en la salvación, el zombi queda en {1} punto de golpe.",
 "If the lemure dies in the Nine Hells, it revives with all its Hit Points in {1} days unless it is killed by a creature under the effects of a Bless spell or its remains are sprinkled with Holy Water.":
    "Si el lémur muere en los Nueve Infiernos, revive con todos sus puntos de golpe en {1} días, salvo que lo mate una criatura bajo los efectos del conjuro Bendición o que sus restos sean rociados con agua bendita.",
 "The wight can have no more than twelve zombies under its control at a time.": "El tumulario no puede tener más de doce zombis bajo su control a la vez.",
 "The wraith can have no more than seven specters under its control at a time.": "La aparición no puede tener más de siete espectros bajo su control a la vez.",
 "The specter is under the wraith’s control.": "El espectro queda bajo el control de la aparición.",
 "The wraith targets a Humanoid corpse within {1} feet of itself that has been dead for no longer than {2} minute.":
    "La aparición elige como objetivo un cadáver de humanoide a {1} pies o menos de ella que lleve muerto como máximo {2} minuto.",
 "The target’s spirit rises as a Specter in the space of its corpse or in the nearest unoccupied space.":
    "El espíritu del objetivo se alza como un espectro en el espacio de su cadáver o en el espacio desocupado más cercano.",
 "A Humanoid slain by this attack rises {1} hours later as a Zombie under the wight’s control, unless the Humanoid is restored to life or its body is destroyed.":
    "Un humanoide muerto por este ataque se alza {1} horas después como un zombi bajo el control del tumulario, salvo que el humanoide sea devuelto a la vida o su cuerpo sea destruido.",
 "If a Humanoid is slain by this attack, a Shadow rises from the corpse {1} hours later.":
    "Si un humanoide muere por este ataque, una sombra se alza de su cadáver {1} horas después.",
 "A creature dies and turns to dust if reduced to {1} Hit Points by this attack.":
    "Una criatura muere y se convierte en polvo si este ataque la reduce a {1} puntos de golpe.",
 "If the target is a creature, its Hit Point maximum decreases by an amount equal to the damage taken.":
    "Si el objetivo es una criatura, su máximo de puntos de golpe disminuye en una cantidad igual al daño sufrido.",
 "The target’s Hit Point maximum decreases by an amount equal to the Necrotic damage taken, and the vampire regains Hit Points equal to that amount.":
    "El máximo de puntos de golpe del objetivo disminuye en una cantidad igual al daño necrótico sufrido, y el vampiro recupera puntos de golpe por esa misma cantidad.",
 "The target dies if this reduces that score to {1}.": "El objetivo muere si esto reduce esa puntuación a {1}.",
 "The vampire has these weaknesses:": "El vampiro tiene estas debilidades:",
 "The vampire can’t enter a residence without an invitation from an occupant.": "El vampiro no puede entrar en una residencia sin la invitación de un ocupante.",
 "The vampire takes {1} if it ends its turn in running water.": "El vampiro sufre {1} si termina su turno en agua corriente.",
 "The vampire takes {1} if it starts its turn in sunlight.": "El vampiro sufre {1} si empieza su turno bajo la luz del sol.",
 "The vampire is destroyed if a weapon that deals Piercing damage is driven into the vampire’s heart while the vampire has the Incapacitated condition.":
    "El vampiro es destruido si se le clava en el corazón un arma que inflija daño perforante mientras tiene la condición de incapacitado.",

 # --- condiciones y efectos
 "The target has the Frightened condition.": "El objetivo tiene la condición de asustado.",
 "The target has the Frightened condition until the end of the mummy’s next turn.":
    "El objetivo tiene la condición de asustado hasta el final del próximo turno de la momia.",
 "The target has the Frightened condition until the start of the lion’s next turn.":
    "El objetivo tiene la condición de asustado hasta el comienzo del próximo turno del león.",
 "The target has the Charmed condition until the start of the pirate’s next turn.":
    "El objetivo tiene la condición de encantado hasta el comienzo del próximo turno del pirata.",
 "The target has the Charmed condition until the song ends and repeats the save at the end of each of its turns.":
    "El objetivo tiene la condición de encantado hasta que el canto termine y repite la salvación al final de cada uno de sus turnos.",
 "The target has the Paralyzed condition until the end of its next turn.": "El objetivo tiene la condición de paralizado hasta el final de su próximo turno.",
 "The target has the Poisoned condition until the end of its next turn.": "El objetivo tiene la condición de envenenado hasta el final de su próximo turno.",
 "The target has the Poisoned condition until the start of its next turn.": "El objetivo tiene la condición de envenenado hasta el comienzo de su próximo turno.",
 "The target has the Grappled condition (escape DC {1}).": "El objetivo tiene la condición de agarrado (CD de escape {1}).",
 "The target has the Restrained condition until the web is destroyed (AC {1}; HP {2}; Vulnerability to Fire damage; Immunity to Poison and Psychic damage).":
    "El objetivo tiene la condición de apresado hasta que la telaraña sea destruida (CA {1}; PG {2}; vulnerabilidad al daño de fuego; inmunidad al daño de veneno y psíquico).",
 "If the target is a Large or smaller creature, it has the Grappled condition (escape DC {1}).":
    "Si el objetivo es una criatura Grande o más pequeña, tiene la condición de agarrado (CD de escape {1}).",
 "If the target is a Medium or smaller creature, it has the Grappled condition (escape DC {1}).":
    "Si el objetivo es una criatura Mediana o más pequeña, tiene la condición de agarrado (CD de escape {1}).",
 "If the target is a Medium or smaller creature, it has the Grappled condition (escape DC {1}) from one of two claws.":
    "Si el objetivo es una criatura Mediana o más pequeña, tiene la condición de agarrado (CD de escape {1}) por una de las dos garras.",
 "If the target is a Large or smaller creature, it has the Prone condition.": "Si el objetivo es una criatura Grande o más pequeña, tiene la condición de derribado.",
 "If the target is a Medium or smaller creature, it has the Prone condition.": "Si el objetivo es una criatura Mediana o más pequeña, tiene la condición de derribado.",
 "If the target is a Large or smaller creature and the skeleton moved {1}+ feet straight toward it immediately before the hit, the target has the Prone condition.":
    "Si el objetivo es una criatura Grande o más pequeña y el esqueleto se movió {1} o más pies en línea recta hacia ella inmediatamente antes del impacto, el objetivo tiene la condición de derribado.",
 "If the target is a Large or smaller creature and the skeleton moved {1}+ feet straight toward it immediately before the hit, the target takes an extra {2} and has the Prone condition.":
    "Si el objetivo es una criatura Grande o más pequeña y el esqueleto se movió {1} o más pies en línea recta hacia ella inmediatamente antes del impacto, el objetivo sufre {2} adicional y tiene la condición de derribado.",
 "If the target is a Medium or smaller creature and the boar moved {1}+ feet straight toward it immediately before the hit, the target takes an extra {2} and has the Prone condition.":
    "Si el objetivo es una criatura Mediana o más pequeña y el jabalí se movió {1} o más pies en línea recta hacia ella inmediatamente antes del impacto, el objetivo sufre {2} adicional y tiene la condición de derribado.",
 "If the target is a Large or smaller creature, the tough pushes the target up to {1} feet straight away from itself.":
    "Si el objetivo es una criatura Grande o más pequeña, el matón la empuja hasta {1} pies en línea recta alejándola de sí.",
 "A Huge or smaller creature adhered to the mimic has the Grappled condition (escape DC {1}).":
    "Una criatura Enorme o más pequeña adherida al mímico tiene la condición de agarrado (CD de escape {1}).",
 "Ability checks made to escape this grapple have Disadvantage.": "Las pruebas de característica para escapar de esta presa tienen desventaja.",
 "While Grappled, the target has the Restrained condition.": "Mientras esté agarrado, el objetivo tiene la condición de apresado.",
 "While Charmed, the target has the Incapacitated condition and ignores the Luring Song of other harpies.":
    "Mientras esté encantado, el objetivo tiene la condición de incapacitado e ignora el Canto seductor de otras arpías.",
 "While Poisoned, the creature can take either an action or a Bonus Action on its turn, not both, and it can’t take Reactions.":
    "Mientras esté envenenada, la criatura puede realizar en su turno una acción o una acción adicional, no ambas, y no puede realizar reacciones.",
 "It takes {1} if it ends its turn inside an object.": "Sufre {1} si termina su turno dentro de un objeto.",
 "It can’t use this trait if it has the Incapacitated condition.": "No puede usar este rasgo si tiene la condición de incapacitado.",
 "At the end of each of its turns, the target repeats the save, ending the effect on itself on a success.":
    "Al final de cada uno de sus turnos, el objetivo repite la salvación y, si tiene éxito, el efecto termina para él.",
 "First Failure: The target has the Restrained condition and repeats the save at the end of its next turn if it is still Restrained, ending the effect on itself on a success.":
    "Primer fallo: el objetivo tiene la condición de apresado y repite la salvación al final de su próximo turno si sigue apresado; si tiene éxito, el efecto termina para él.",
 "Second Failure: The target has the Petrified condition instead of the Restrained condition.":
    "Segundo fallo: el objetivo tiene la condición de petrificado en lugar de la de apresado.",
 "If the basilisk sees its reflection in the Cone, the basilisk must make this save.":
    "Si el basilisco ve su reflejo en el cono, debe hacer esta salvación.",
 "If the target is a creature that isn’t an Undead or elf, it is subjected to the following effect.":
    "Si el objetivo es una criatura que no es un no muerto ni un elfo, queda sujeto al efecto siguiente.",
 "If the target is a non-Undead creature, it is subjected to the following effect.":
    "Si el objetivo es una criatura que no es un no muerto, queda sujeto al efecto siguiente.",
 "If the target is a creature, it is cursed.": "Si el objetivo es una criatura, queda maldito.",
 "While cursed, the target can’t regain Hit Points, its Hit Point maximum doesn’t return to normal when finishing a Long Rest, and its Hit Point maximum decreases by {1} ({2}) every {3} hours that elapse.":
    "Mientras esté maldito, el objetivo no puede recuperar puntos de golpe, su máximo de puntos de golpe no vuelve a la normalidad al terminar un descanso largo y su máximo de puntos de golpe disminuye en {1} ({2}) por cada {3} horas que pasen.",
 "The target is immune to this ghast’s Stench for {1} hours.": "El objetivo es inmune al Hedor de este ghast durante {1} horas.",
 "The target is immune to this ghost’s Horrific Visage for {1} hours.": "El objetivo es inmune al Rostro horripilante de este fantasma durante {1} horas.",
 "The target is immune to this ghost’s Possession for {1} hours.": "El objetivo es inmune a la Posesión de este fantasma durante {1} horas.",
 "The target is immune to this harpy’s Luring Song for {1} hours.": "El objetivo es inmune al Canto seductor de esta arpía durante {1} horas.",
 "The target is immune to this mummy’s Dreadful Glare for {1} hours.": "El objetivo es inmune a la Mirada espantosa de esta momia durante {1} horas.",
 "If the target is more than {1} feet from the harpy, the target moves on its turn toward the harpy by the most direct route, trying to get within {2} feet of the harpy.":
    "Si el objetivo está a más de {1} pies de la arpía, en su turno se mueve hacia ella por la ruta más directa, intentando acercarse a {2} pies o menos.",
 "It doesn’t avoid Opportunity Attacks; however, before moving into damaging terrain (such as lava or a pit) and whenever it takes damage from a source other than the harpy, the target repeats the save.":
    "No evita los ataques de oportunidad; sin embargo, antes de entrar en terreno dañino (como lava o un foso) y siempre que sufra daño de una fuente que no sea la arpía, el objetivo repite la salvación.",
 "The harpy sings a magical melody, which lasts until the harpy’s Concentration ends on it.":
    "La arpía canta una melodía mágica que dura hasta que termina la concentración de la arpía en ella.",

 # --- fantasma
 "The ghost can move through other creatures and objects as if they were Difficult Terrain.":
    "El fantasma puede moverse a través de otras criaturas y objetos como si fueran terreno difícil.",
 "The specter can move through other creatures and objects as if they were Difficult Terrain.":
    "El espectro puede moverse a través de otras criaturas y objetos como si fueran terreno difícil.",
 "The wraith can move through other creatures and objects as if they were Difficult Terrain.":
    "La aparición puede moverse a través de otras criaturas y objetos como si fueran terreno difícil.",
 "The ghost can see {1} feet into the Ethereal Plane when it is on the Material Plane.":
    "El fantasma puede ver {1} pies dentro del Plano Etéreo cuando está en el Plano Material.",
 "The ghost can’t be targeted by any attack, spell, or other effect, except ones that specifically target Undead.":
    "El fantasma no puede ser objetivo de ningún ataque, conjuro u otro efecto, salvo los que afecten específicamente a no muertos.",
 "The ghost casts the Etherealness spell, requiring no spell components and using Charisma as the spellcasting ability.":
    "El fantasma lanza el conjuro Etereidad, sin necesitar componentes y usando Carisma como aptitud mágica.",
 "The ghost is visible on the Material Plane while on the Border Ethereal and vice versa, but it can’t affect or be affected by anything on the other plane.":
    "El fantasma es visible en el Plano Material mientras está en el Etéreo Fronterizo y viceversa, pero no puede afectar ni ser afectado por nada del otro plano.",
 "The target is possessed by the ghost; the ghost disappears, and the target has the Incapacitated condition and loses control of its body.":
    "El fantasma posee al objetivo; el fantasma desaparece, y el objetivo tiene la condición de incapacitado y pierde el control de su cuerpo.",
 "The ghost now controls the body, but the target retains awareness.": "El fantasma controla ahora el cuerpo, pero el objetivo conserva la consciencia.",
 "The ghost’s game statistics are the same, except it uses the possessed target’s Speed, as well as the target’s Strength, Dexterity, and Constitution modifiers.":
    "Las estadísticas de juego del fantasma no cambian, salvo que usa la Velocidad del objetivo poseído y sus modificadores de Fuerza, Destreza y Constitución.",
 "The possession lasts until the body drops to {1} Hit Points or the ghost leaves as a Bonus Action.":
    "La posesión dura hasta que el cuerpo queda en {1} puntos de golpe o el fantasma lo abandona como acción adicional.",
 "When the possession ends, the ghost appears in an unoccupied space within {1} feet of the target, and the target is immune to this ghost’s Possession for {2} hours.":
    "Cuando termina la posesión, el fantasma aparece en un espacio desocupado a {1} pies o menos del objetivo, y este es inmune a la Posesión de este fantasma durante {2} horas.",
 "Any equipment it is wearing or carrying isn’t transformed.": "El equipo que lleve puesto o transporte no se transforma.",
 "Its game statistics are the same in each form, except for its Speed.": "Sus estadísticas de juego son las mismas en cada forma, salvo por su Velocidad.",
 "The imp casts Invisibility on itself, requiring no spell components and using Charisma as the spellcasting ability.":
    "El diablillo se lanza Invisibilidad a sí mismo, sin necesitar componentes y usando Carisma como aptitud mágica.",
 "The quasit casts Invisibility on itself, requiring no spell components and using Charisma as the spellcasting ability.":
    "El quasit se lanza Invisibilidad a sí mismo, sin necesitar componentes y usando Carisma como aptitud mágica.",
 "The imp shape-shifts to resemble a rat (Speed {1} ft.), a raven ({2} ft., Fly {3} ft.), or a spider ({4} ft., Climb {5} ft.), or it returns to its true form.":
    "El diablillo cambia de forma para parecerse a una rata (Velocidad {1} pies), un cuervo ({2} pies, volar {3} pies) o una araña ({4} pies, trepar {5} pies), o vuelve a su forma verdadera.",
 "The quasit shape-shifts to resemble a bat (Speed {1} ft., Fly {2} ft.), a centipede ({3} ft., Climb {4} ft.), or a toad ({5} ft., Swim {6} ft.), or it returns to its true form.":
    "El quasit cambia de forma para parecerse a un murciélago (Velocidad {1} pies, volar {2} pies), un ciempiés ({3} pies, trepar {4} pies) o un sapo ({5} pies, nadar {6} pies), o vuelve a su forma verdadera.",

 # --- mímico y cubo
 "The mimic adheres to anything that touches it.": "El mímico se adhiere a cualquier cosa que lo toque.",
 "The mimic shape-shifts to resemble a Medium or Small object while retaining its game statistics, or it returns to its true blob form.":
    "El mímico cambia de forma para parecerse a un objeto Mediano o Pequeño conservando sus estadísticas de juego, o vuelve a su verdadera forma amorfa.",
 "The cube fills its entire space and is transparent.": "El cubo llena todo su espacio y es transparente.",
 "Even when the cube is in plain sight, a creature must succeed on a DC {1} Wisdom (Perception) check to notice the cube if the creature hasn’t witnessed the cube move or otherwise act.":
    "Aunque el cubo esté a plena vista, una criatura debe superar una prueba de Sabiduría (Percepción) CD {1} para advertirlo si no lo ha visto moverse o actuar.",
 "The cube can move through the spaces of Large or smaller creatures if it has room inside itself to contain them (see the Ooze Cube trait).":
    "El cubo puede moverse por los espacios de criaturas Grandes o más pequeñas si tiene sitio en su interior para contenerlas (véase el rasgo Cubo de cieno).",
 "Creatures inside the cube have Total Cover, and the cube can hold one Large creature or up to four Medium or Small creatures inside itself at a time.":
    "Las criaturas dentro del cubo tienen cobertura total, y el cubo puede contener a una criatura Grande o hasta cuatro criaturas Medianas o Pequeñas en su interior a la vez.",
 "As an action, a creature within {1} feet of the cube can pull a creature or an object out of the cube by succeeding on a DC {2} Strength (Athletics) check, and the puller takes {3}.":
    "Como acción, una criatura a {1} pies o menos del cubo puede sacar del cubo a una criatura o un objeto superando una prueba de Fuerza (Atletismo) CD {2}, y quien tira sufre {3}.",
 "The cube moves up to its Speed without provoking Opportunity Attacks.": "El cubo se mueve hasta su Velocidad sin provocar ataques de oportunidad.",
 "An engulfed target is suffocating, can’t cast spells with a Verbal component, has the Restrained condition, and takes {1} at the start of each of the cube’s turns.":
    "Un objetivo engullido se asfixia, no puede lanzar conjuros con componente verbal, tiene la condición de apresado y sufre {1} al comienzo de cada turno del cubo.",
 "When the cube moves, the engulfed target moves with it.": "Cuando el cubo se mueve, el objetivo engullido se mueve con él.",
 "An engulfed target can try to escape by taking an action to make a DC {1} Strength (Athletics) check.":
    "Un objetivo engullido puede intentar escapar usando una acción para hacer una prueba de Fuerza (Atletismo) CD {1}.",
 "On a successful check, the target escapes and enters the nearest unoccupied space.": "Si tiene éxito, el objetivo escapa y entra en el espacio desocupado más cercano.",
 "Other creatures can enter that space, but a creature that does so is subjected to the cube’s Engulf and has Disadvantage on the saving throw.":
    "Otras criaturas pueden entrar en ese espacio, pero la que lo haga queda sujeta al Engullir del cubo y tiene desventaja en la salvación.",
 "If there is no unoccupied space, the target fails the save instead.": "Si no hay un espacio desocupado, el objetivo falla la salvación.",
 "After {1} minute, it succeeds automatically.": "Pasado {1} minuto, tiene éxito automáticamente.",

 # --- varios
 "If the assassin is subjected to an effect that allows it to make a Dexterity saving throw to take only half damage, the assassin instead takes no damage if it succeeds on the save and only half damage if it fails.":
    "Si el asesino queda sujeto a un efecto que le permite hacer una salvación de Destreza para sufrir solo la mitad del daño, en su lugar no sufre daño si tiene éxito en la salvación y solo la mitad si la falla.",
 "The cultist casts the Spiritual Weapon spell, using the same spellcasting ability as Spellcasting.":
    "El cultista lanza el conjuro Arma espiritual, usando la misma aptitud mágica que Lanzamiento de conjuros.",
 "The mage casts Misty Step, using the same spellcasting ability as Spellcasting.":
    "El mago lanza Paso brumoso, usando la misma aptitud mágica que Lanzamiento de conjuros.",
 "The priest casts Bless, Dispel Magic, Healing Word, or Lesser Restoration, using the same spellcasting ability as Spellcasting.":
    "El sacerdote lanza Bendición, Disipar magia, Palabra de curación o Restablecimiento menor, usando la misma aptitud mágica que Lanzamiento de conjuros.",
 "The priest casts Bless, Healing Word, or Sanctuary, using the same spellcasting ability as Spellcasting.":
    "El sacerdote lanza Bendición, Palabra de curación o Santuario, usando la misma aptitud mágica que Lanzamiento de conjuros.",
 "The archmage casts one of the following spells, using Intelligence as the spellcasting ability (spell save DC {1}):":
    "El archimago lanza uno de los siguientes conjuros, usando Inteligencia como aptitud mágica (CD de salvación de conjuros {1}):",
 "The mage casts one of the following spells, using Intelligence as the spellcasting ability (spell save DC {1}):":
    "El mago lanza uno de los siguientes conjuros, usando Inteligencia como aptitud mágica (CD de salvación de conjuros {1}):",
 "The cultist casts one of the following spells, using Wisdom as the spellcasting ability (spell save DC {1}, +{2} to hit with spell attacks):":
    "El cultista lanza uno de los siguientes conjuros, usando Sabiduría como aptitud mágica (CD de salvación de conjuros {1}, +{2} para impactar con ataques de conjuro):",
 "The druid casts one of the following spells, using Wisdom as the spellcasting ability (spell save DC {1}):":
    "El druida lanza uno de los siguientes conjuros, usando Sabiduría como aptitud mágica (CD de salvación de conjuros {1}):",
 "The priest casts one of the following spells, using Wisdom as the spellcasting ability (spell save DC {1}):":
    "El sacerdote lanza uno de los siguientes conjuros, usando Sabiduría como aptitud mágica (CD de salvación de conjuros {1}):",
 "The priest casts one of the following spells, using Wisdom as the spellcasting ability:":
    "El sacerdote lanza uno de los siguientes conjuros, usando Sabiduría como aptitud mágica:",
 "With a {1}-foot running start, the lion can Long Jump up to {2} feet.":
    "Con una carrerilla de {1} pies, el león puede hacer un salto de longitud de hasta {2} pies.",
}
