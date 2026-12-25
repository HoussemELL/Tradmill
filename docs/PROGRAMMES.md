# Programmes prédéfinis, pilotage Zone 2 et Apple Watch

Toutes les vitesses sont en km/h. Les programmes sont installés au premier lancement (et
ajoutés à une installation existante). Ils sont tous **verrouillés** (révision 13) : chaque
séance est comparée aux précédentes du même programme. Pour une variante, dupliquez-le ;
*Programmes › + › Réinitialiser les programmes prédéfinis* remet les cinq programmes en place.

## 1. La bibliothèque (révision 13)

Révision 10 (22/12) : **catalogue réduit à quatre programmes prédéfinis**, plus vos programmes
personnels (dont « 12 min rapide », conservé tel quel). Sur une installation existante, au premier
lancement de la nouvelle version :

- retirés : Zone 2 Endurance, Interval Run 9/11, HIIT Run 11, Football Endurance (niveaux 1 à 3),
  Brisk Walk, Post-Meal Walk, ainsi que les programmes personnels nommés exactement « HIIT perso »,
  « Marche active 30 min », « Intervalles marche/course » et « Collines » ;
- **seule la fiche du programme est supprimée** : chaque séance de l'historique garde sa propre
  copie du programme suivi, donc ses statistiques, ses graphiques, l'export Rythme et les séances
  écrites dans Apple Santé restent intacts ;
- un programme retiré n'est jamais réinstallé ; création, modification, duplication et import
  restent disponibles ;
- Zone 2 Auto et Cardio Baseline ne changent pas (mêmes identifiants, mêmes étapes, mêmes séries
  de comparaison).

Révision 13 (25/12) : **Football – Match Simulator 50 remplacé par Football – Match Simulator 48**
(efforts de 75 s tenant compte des transitions du tapis) ; **Energy Recovery niveaux 2 et 3** ajustés
aux transitions, niveau 1 inchangé. Cardio Baseline, Zone 2 Auto, Football – RSA et vos programmes
(dont « 12 min rapide ») ne changent pas ; les séances passées gardent leur copie du programme.

Révision 12 (23/12) : Football – Match Simulator 60 remplacé par Football – Match Simulator 50
(retiré des installations existantes, jamais réinstallé). Aucun autre programme ne change ; les
séances passées gardent leur copie du programme.

Révision 11 (23/12) : ajout de Football – Match Simulator 60.

Les révisions précédentes (7 : passage au RUN100 à plat ; 8 : plafond de Zone 2 Auto à 9 km/h ;
9 : Zone 2 Endurance à 8,5 puis 8 km/h) restent décrites dans l'historique Git.

| Programme | Version | Durée | Étapes (durée · km/h) |
|---|---|---|---|
| **Zone 2 Auto** ❤️ | 5 | 35 min | 5 min 4,0 → 5,5 progressif → 25 min pilotées par la FC (départ : vitesse tenue en zone 2 la dernière fois, sinon 5,8 ; limites 4–9) → 5 min 4,0 → 3,5 |
| **Cardio Baseline** | 3 | 30 min | 5 min · 4,0 → 20 min · 6,0 → 5 min · 3,8 |
| **Football – Energy Recovery** | 1 | 27 / 29,5 / 33 min | 3 min · 5 → 3 min · 7 → 4 min · 9 → niveau 1 : **4 × (2 min · effort + 1 min · 5)** → 5 min · 4 ; niveaux 2 et 3 : **5 ou 6 × (2 min 15 · effort + 1 min 15 · 5)** → 2 min · 4 prolongeable (niveau 3 ⚠️) ; effort 14 km/h proposés, réglable avant le départ |
| **Football – Match Simulator 48** ⚽ | 1 | 48 min | échauffement 8 min → 3 blocs (12 min 45, 13 min 45, 11 min 30) avec une période « Gardien » de 2 min à 4 km/h dans chacun, efforts de 75 s → 2 min · 4 prolongeable ; 6 000 m théoriques (détail plus bas) |
| **Football – RSA** 🏃 | 1 | ≈ 24 min | dehors, sans tapis : 10 min d'échauffement progressif → 2 séries de 5 accélérations de 15–20 m (40 s de récupération entre les accélérations, 3 min entre les séries) → 5 min de retour au calme |

⚠️ **Avancé** : le départ (iPhone ou Watch) demande une confirmation explicite.

- **Seul Zone 2 Auto règle la vitesse selon la FC**.
- **Cardio Baseline** : verrouillé, aucun ajustement automatique (protocole 3, RUN100 à plat).

### Football – Energy Recovery (tapis)

Objectif : améliorer la capacité aérobie des muscles (oxydative), la récupération énergétique
entre les efforts intenses et la résistance à la fatigue. **Niveau** et **vitesse d'effort** se
choisissent sur l'écran Séance avant le départ (sélecteur Niveau 1/2/3, réglage de 8 à 20 km/h
par pas de 0,5, 14 km/h proposés) ; la vitesse est **toujours ramenée au maximum du tapis connecté**
(14 km/h sur le RUN100). Le choix est mémorisé et repris pour un lancement depuis la montre, dont
le catalogue affiche « Niveau 2 · 5 répétitions · effort 14 km/h ». Le programme utilise le
pilotage FTMS habituel ; les écarts de vitesse (ex. 5 → 14 km/h) sont franchis par paliers de
1 km/h au plus (*Réglages › Séance › Transitions progressives*). La séance enregistre son niveau :
les comparaisons se font entre séances **du même niveau**.

**Transitions du RUN100** (mesurées) : 5 → 14 km/h ≈ 13,6 s, 7 → 14 ≈ 10,7 s, 4 → 14 ≈ 15,7 s,
14 → 5 ≈ 13,6 s, et le chrono de la phase tourne pendant ce temps. Le 24/12 (niveau 1), le tapis a
annoncé 14 km/h pendant ≈ 106 s sur chaque effort de 120 s, et 5 km/h pendant ≈ 46 s sur chaque
récupération de 60 s. Révision 13 : le **niveau 1 reste strictement inchangé** (même empreinte que
les séances passées). Les **niveaux 2 et 3** compensent : efforts de **135 s** et récupérations de
**75 s** (≈ 121 s à la vitesse d'effort et ≈ 61 s à 5 km/h d'après le modèle), retour au calme de
2 min prolongeable ; 29 min 30 et 33 min. Ces durées sont fixes : jamais prolongées si le tapis
tarde. Leur empreinte change : elles ne sont pas comparées aux anciennes séances de niveau 2 ou 3.

### Football – RSA (Repeated Sprint Ability, dehors)

Objectif : répéter des accélérations explosives avec des récupérations courtes. **Aucune commande
n'est envoyée au tapis** (il n'a pas besoin d'être connecté) : l'iPhone fait tourner un chronomètre
guidé, la montre fournit la FC et sert de télécommande.

- Démarrage depuis l'iPhone (écran Séance) ou depuis la montre ; l'exercice Watch est lancé en
  **fractionné, en extérieur** (tracé GPS).
- Chaque accélération (« rapide mais pas au maximum », 15 à 20 m) se termine par **« Accélération
  terminée »** : gros bouton sur l'iPhone, bouton **Terminé** sur l'écran principal de la montre.
  La récupération (40 s, ou 3 min entre les séries) démarre alors. Sans appui, l'accélération se
  clôt seule après 15 s et compte comme **non validée**.
- Signaux : sur l'iPhone, annonce vocale de chaque phase (même en mode silencieux) et vibration ;
  sur la montre, vibration et son à chaque changement ; décompte « 3, 2, 1 » avant chaque
  accélération sur les deux.
- Gardez l'iPhone à portée de la montre (≈ 10–20 m) : le chrono et la validation passent par lui.
- La séance est enregistrée dans l'historique habituel ; dans Santé : fractionné (HIIT), en
  extérieur (par la montre si son exercice a tourné).

### Football – Match Simulator 48 (tapis)

Remplace Football – Match Simulator 50 depuis la révision 13. Version unique, conçue pour les
transitions du RUN100 : **48 min, 6 000 m théoriques (7,5 km/h de moyenne)**, 14 km/h au plus.
Efforts rapides de **75 s** (environ une minute à la vitesse cible une fois l'accélération faite),
trois périodes « Gardien » de **2 min** à 4 km/h, pas de longue marche continue, retour au calme de
2 min **prolongeable**. Objectif : récupération énergétique entre les accélérations et résistance à
la fatigue musculaire.

| Partie | Étapes (durée · km/h) | Distance théorique |
|---|---|---|
| Échauffement (8 min) | 2 min · 4 → 3 min · 6 → 3 min · 8 | 833 m |
| Bloc 1 – Mise en rythme (12 min 45) | 2 min · 7,5 → 75 s · **12** → 1 min · 7 → 1 min · 4,5 → 75 s · **14** → **Gardien 2 min · 4** → 75 s · **14** → 1 min · 7 → 2 min · 5,5 | 1 708 m |
| Bloc 2 – Haute intensité (13 min 45) | 2 min · 7,5 → 1 min · 4,5 → 75 s · **14** → 1 min · 7 → 2 min · 5,5 → 75 s · **14** → 1 min · 7 → **Gardien 2 min · 4** → 75 s · **14** → 1 min · 7 | 1 867 m |
| Bloc 3 – Résistance à la fatigue (11 min 30) | 1 min · 4,5 → 2 min · 7,5 → 2 min · 5,5 → 75 s · **14** → 1 min · 7 → **Gardien 2 min · 4** → 75 s · **14** → 1 min · 7 | 1 458 m |
| Retour au calme (2 min, prolongeable) | 2 min · 4 | 133 m |

Total vérifié par les tests : 2 880 s, 6 000 m théoriques hors transitions, 600 s d'efforts rapides
dont 525 s à 14 km/h, 360 s de Gardien (débuts à 14:30, 30:15 et 41:45), 120 s de retour au calme.

**Prévision avec les transitions** (paliers de 1 km/h toutes les ~1,65 s ; le modèle retrouve les
3 730 m et les ≈ 433 s annoncées à 14 km/h de la séance Energy Recovery du 24/12) :
**≈ 5 954 m**, et temps estimé à chaque vitesse cible :

| Vitesse cible | Programmé | Estimé à la cible |
|---|---|---|
| 14 km/h | 525 s (7 × 75 s) | ≈ 422 s (≈ 60 s par effort) |
| 12 km/h | 75 s | ≈ 68 s |
| 8 km/h | 180 s | ≈ 178 s |
| 7,5 km/h | 360 s | ≈ 355 s |
| 7 km/h | 420 s | ≈ 353 s |
| 6 km/h | 180 s | ≈ 178 s |
| 5,5 km/h | 360 s | ≈ 355 s |
| 4,5 km/h | 180 s | ≈ 170 s |
| 4 km/h | 600 s | ≈ 571 s |

Le reste (≈ 230 s) est du temps de transition : le chrono de chaque phase démarre à sa frontière,
avant que la vitesse cible soit atteinte. Les durées sont fixes : jamais prolongées si le tapis
tarde, et la vitesse n'est **jamais** augmentée pour rattraper une distance ou un retard.

- **Réduire durablement l'intensité** : une baisse de vitesse (bouton −) pendant un effort devient un
  **plafond** pour tous les efforts suivants ; ils ne remontent pas d'eux-mêmes à 14 km/h. Un bandeau
  « Intensité réduite : efforts plafonnés à … km/h » s'affiche avec le bouton **Rétablir** (aussi sur
  la page Vitesse de la montre). Remonter soi-même la vitesse prévue pendant un effort lève aussi le
  plafond. Une baisse pendant une récupération reste temporaire (jusqu'à la phase suivante). Les
  plafonds sont enregistrés dans la séance et l'export JSON (`intensityCaps`). Une séance réduite est
  marquée « programme modifié » : elle n'entre pas dans les comparaisons.
- **Prolonger le retour au calme** : pendant le retour au calme, bandeau avec le bouton **Prolonger**
  (aussi sur la page Vitesse de la montre). À la fin du programme, le tapis reste à 4 km/h jusqu'à
  ce que vous arrêtiez la séance ; le temps ajouté compte dans le temps actif et apparaît dans
  l'export (`cooldownExtensionSeconds`). Sans appui, la séance s'arrête comme avant.
- **Séquence figée** : identique à chaque séance (même empreinte) ; seules les séances de cette
  séquence sont comparées entre elles (le 48 n'est comparé ni au 50 ni au 60).
- Une marche à 4 km/h n'est pas un vrai poste de gardien : la récupération mesurée est active.
- Les séances faites avec Match Simulator 60 ou 50 gardent leur copie du programme et leur bilan.

**Bilan spécifique** (fin de séance et historique ; remplace la liste des 30 phases) :

- **Les trois blocs** : distance réelle et théorique, FC moyenne et maximale, temps par zone, baisse
  de FC 30 et 60 s après chaque effort (seulement si l'effort suivant ne commence pas avant), et deux
  notes à saisir de 0 à 10 : **fatigue musculaire** et **difficulté respiratoire**. Elles sont
  enregistrées dans la séance (et dans les exports JSON, `blockFeedback`). Lecture rapide (bloc le plus coûteux,
  récupération au fil des blocs) et tableau des séances précédentes de la même séquence.
- **Récupération pendant les périodes Gardien** : FC au début de la période,
  baisse à 30 s, 60 s et 2 min (2 min seulement pour les périodes de plus de 2 min), FC en fin de
  période et minimale, délai avant de repasser sous la zone 2, évolution d'une période à l'autre,
  et comparaison avec les séances précédentes de la même séquence. Ce n'est pas une mesure directe
  de la fonction mitochondriale.
- **Transitions et temps à la vitesse cible** (aussi pour Energy Recovery) : pour chaque effort et la
  récupération qui suit, durée programmée, durée de transition (du début de la phase à la première
  vitesse annoncée à la cible) et durée à la vitesse cible ; totaux des efforts et des récupérations.
  Ces durées utilisent la vitesse **annoncée par le tapis** (FTMS), pas une mesure indépendante de la
  vitesse mécanique réelle de la bande.

### Bilan des répétitions (les deux programmes football)

Dans le bilan de fin de séance et dans l'historique, la carte **Répétitions** (ou **Accélérations**)
donne, pour chaque effort : FC moyenne et maximale, FC en fin d'effort, baisse de FC 30 s et 60 s
après la fin de l'effort (seulement si la récupération dure assez longtemps et si la FC est mesurée
à ces instants : la récupération de 40 s du RSA ne permet pas la mesure à 60 s), le nombre
d'efforts menés à terme (accélérations validées ; efforts sur tapis tenus au moins 80 % de leur
durée), l'évolution de la récupération entre la première et la dernière répétition (graphique),
et la comparaison avec les 5 séances précédentes **du même programme et du même niveau** (baisse
moyenne à 30/60 s, répétitions faites, vitesse d'effort). La baisse de FC reflète la récupération
cardiaque ; ce n'est **pas** une mesure directe de la fonction mitochondriale. Ces deux programmes
n'apparaissent pas dans *Historique › Progression*, qui compare une phase à vitesse fixe.

### Organisation (bibliothèque d'alternatives, pas un plan hebdomadaire)

| Rôle | Programme |
|---|---|
| Endurance principale | Zone 2 Auto |
| Test de référence (toutes les 2 semaines, à la place de Zone 2) | Cardio Baseline |
| Préparation football sur tapis : récupération entre efforts intenses | Football – Energy Recovery (niveau 1, puis 2, puis 3) |
| Préparation football dehors : sprints répétés | Football – RSA |
| Simulation de match (foot à 5, permutations au poste de gardien) | Football – Match Simulator 48 |

Foulée ne recommande aucune séance automatiquement. Une semaine avec un match intense, trois
séances de musculation et une cheville à ménager, privilégiez Zone 2 Auto ou une marche plutôt
qu'un second fractionné intense.

### Inclinaison

Le Domyos Compact RUN100 n'a qu'une inclinaison manuelle (pieds à 0 ou 3 %), ni pilotable ni
mesurée en FTMS : Foulée n'envoie aucune consigne d'inclinaison et ne l'affiche plus. Gardez les
pieds à plat pour que les séances restent comparables entre elles.

## 2. Transitions et limites du tapis

- Toutes les consignes sont validées contre les capacités lues sur le tapis (plage et
  incrément) avant le départ ; une valeur hors limites bloque le lancement, rien n'est corrigé
  en silence.
- **Transitions progressives** (activées par défaut, *Réglages › Séance*) : un écart de plus
  de 1 km/h entre deux phases est franchi par paliers de 1 km/h ; chaque palier part quand la
  vitesse mesurée a rejoint le précédent (6 s au plus). Exemple 6 → 9 km/h : 7, 8, 9.
  *Pause* et *Arrêter* restent immédiats ; +/− s'appliquent tout de suite.
- Phases progressives (rampes) : la consigne suit la droite début → fin par incréments du
  tapis (4,0 → 5,5 en 5 min : +0,1 toutes les 20 s).

## 3. Pilotage Zone 2 (programme Zone 2 Auto)

**Protocole 3 (révision 5, 25/10) : pilotage centré sur la zone.** Constat sur une séance réelle :
plafond de 7,0 km/h atteint avec une FC encore sous la zone 2 ; la zone n'était atteinte qu'en fin
de séance. Désormais :

| Paramètre | Zone 2 Auto (protocole 3) |
|---|---|
| Limites automatiques | **4,0–9,0 km/h** (plus celles du tapis) |
| Départ | **vitesse mesurée pendant que la FC était en zone 2 lors de la dernière séance Zone 2 Auto** (≥ 2 min en zone), sinon 5,8 km/h |
| Sous la zone | palier selon l'écart : **+0,5** si ≥ 15 bpm sous la zone, **+0,3** si ≥ 8, sinon +0,2 ; au plus une accélération par minute ; **aucune** si la FC monte déjà assez vite pour entrer dans la zone dans la minute (tendance sur 60 s) |
| Dans la zone | vitesse maintenue ; **−0,2 anticipé** si la FC monte vite vers la limite haute ; +0,2 vers le milieu si elle reste dans le bas de la zone sans monter |
| Au-dessus | inchangé (ci-dessous) |

Nouvelle empreinte : les séances Zone 2 Auto suivantes forment une nouvelle série de comparaison.
Un plafond automatique ≥ 8 km/h ne fait pas passer l'exercice Watch en « course » (allure prévue
= vitesse de départ).

Réglages du pilotage d'origine (programmes personnels, éditeur de phase, *Vitesse › Pilotée par la FC*) :

| Paramètre | Défaut |
|---|---|
| Zone visée | 2 (bornes de *Réglages › FC max et zones*) |
| Limites automatiques | 4,0–7,0 km/h (plus celles du tapis) |
| Départ | 5,8 km/h |
| Palier | 0,2 km/h |
| FC filtrée | moyenne glissante sur 18 s (≥ 3 mesures sur au moins 9 s) |
| Entre deux accélérations | 60 s (et 60 s après tout changement) |
| Ralentissement | FC ≥ limite haute − 3 bpm pendant 20 s → −0,2 ; puis toutes les 20 s ; −0,4 si FC > limite haute + 5 |
| Dans la zone | vitesse maintenue ; dans le quart bas de la zone, +0,2 toutes les 120 s au plus (viser le milieu, désactivable) |
| Sans FC | aucune accélération, immédiatement ; vitesse figée 60 s (coupure de la FC de la montre), puis −0,2 toutes les 15 s jusqu'à 4,5 km/h (avant le 01/11 : 15 s puis toutes les 5 s ; une coupure de 74 s coûtait 2 km/h et 9 min hors zone) |

**Sécurité**
- FC indisponible (ceinture/Watch muette, Watch déconnectée → mesure périmée après 5 à 10 s) :
  les accélérations sont désactivées immédiatement et la vitesse est figée ; si la FC ne revient
  pas dans les 60 s, alerte (bandeau + vibration) et retour progressif à l'allure de sécurité tant
  que le tapis est pilotable. (Les tests simulateur ont montré que la FC de la montre arrive par
  à-coups : sans ce délai, un seul message retardé faisait ralentir le tapis.) Quand la FC revient, le
  pilotage reprend, sans accélération avant 60 s.
- Tapis non pilotable (connexion BLE perdue) : la séance se met en pause, le pilotage est
  suspendu, rien ne redémarre sans votre action.
- **Contrôle manuel prioritaire** : un appui sur +/− (iPhone) retire immédiatement le pilote ;
  *Réactiver le pilotage FC* (iPhone ou Watch) le relance depuis la vitesse actuelle, sans saut.
- *Arrêter* reste accessible en permanence (iPhone et Watch) ; la clé de sécurité reste la
  protection de référence.

## 4. Bilans et progression

Après chaque séance (écran de fin et *Historique*) :
- FC moyenne et maximale, vitesse moyenne et maximale ;
- **courbes superposées vitesse / FC** (vitesse à gauche, FC à droite, bande de la zone visée) ;
- **par intervalle** : vitesse moyenne, FC moyenne et maximale, récupération (baisse de FC
  dans les 60 s qui suivent un intervalle suivi d'une phase plus lente), % du temps en zone cible ;
- récupération après l'arrêt de la bande (1 et 2 min, avec une ceinture) ;
- Zone 2 Auto : % de la séance et de la phase pilotée en zone 2, **vitesse moyenne nécessaire
  pour rester en zone 2**, nombre d'ajustements (+, −, sécurité).

*Historique › Progression* regroupe les séances **de protocole identique** (même empreinte :
durées, vitesses, rampes, inclinaisons, réglages du pilote ; le nom ne compte pas) :
- programmes à vitesse fixe (Cardio Baseline…) : **FC de référence** = FC moyenne des
  10 dernières minutes de la phase principale (20 min à 6 km/h pour Cardio Baseline) ;
  une baisse à vitesse identique indique un progrès ;
- Zone 2 Auto : vitesse en zone 2 ; une hausse indique que vous allez plus vite pour la même
  intensité cardiaque ;
- une séance n'est **comparable** que si elle est complète, sans consigne manuelle ni phase
  passée, non interrompue, non simulée et avec assez de FC. Les autres sont affichées, grisées,
  avec la raison.

## 5. Apple Watch

L'app Watch est une télécommande et un écran de suivi de vos programmes ; l'iPhone reste le
seul à piloter le tapis (FTMS), la montre fournit la FC (HKWorkoutSession + HKLiveWorkoutBuilder).

**Accueil** :
- état de l'iPhone et du tapis (« URTM047 prêt », « Tapis non connecté », « iPhone injoignable ») ;
- **Mes programmes** : tous les programmes de l'iPhone (prédéfinis et personnels, dans le même
  ordre), avec durée, vitesse max, frise des étapes, badges *FC auto* et *verrouillé* ;
- une séance en cours sur l'iPhone peut être **suivie** depuis la montre ;
- *Autres* (secondaire) : séance libre sur le tapis, exercice sans tapis (marche/course, FC seule).

**Détail d'un programme** : durée, vitesse et inclinaison max, toutes les étapes (blocs
répétés compris) avec durée, vitesse (fixe, progressive ou automatique) et inclinaison, notes,
bouton **Démarrer** (désactivé avec la raison si le tapis n'est pas prêt).

**Lancement depuis la montre** : *Démarrer* → confirmation → la montre demande à l'iPhone de
démarrer ce programme. L'iPhone vérifie (tapis connecté — il tente le tapis mémorisé pendant 12 s —,
pas d'autre séance, programme compatible, demande de moins de 20 s ; la montre attend 30 s avant d'annoncer l'échec), démarre le tapis puis répond ;
la montre ne lance son exercice qu'après l'acceptation. En cas de refus, la raison s'affiche et
rien ne démarre.

**Séance en cours** (pages horizontales, comme l'app Exercice) :
1. *Commandes* (à gauche) : Arrêter, Pause/Reprendre, Pilotage FC ;
2. *Mesures* : phase et temps restant, FC, zone colorée et bornes, position dans la zone,
   vitesse, inclinaison, durée ;
3. *Programme* : étape en cours, reste, progression du programme, consignes, étape suivante,
   état du pilotage FC, alertes ;
4. *Temps par zone*.

**Synchronisation** :
- catalogue + état du tapis publiés par l'iPhone via `applicationContext` (dernier état gagnant,
  livré même si la montre était hors de portée ; vérifié toutes les 2 s, republié s'il change) ;
- état de séance envoyé chaque seconde (miroir HealthKit, sinon WatchConnectivity) ;
- commandes de la montre **liées à la séance et horodatées** : l'iPhone ignore une commande
  pour une autre séance, une pause de plus de 30 s, et **ne rejoue jamais une reprise retardée**
  (> 8 s) ; un arrêt non remis est mis en file (appliqué s'il arrive dans les 2 min) ;
- **vitesse depuis la montre** (page *Vitesse*, à droite de l'écran principal : −0,5, −0,1,
  +0,1, +0,5) : séance lancée depuis l'iPhone ou depuis la montre. La montre envoie une vitesse
  **cible absolue** (appuis rapprochés cumulés, consigne affichée en orange jusqu'à confirmation),
  jamais un écart : un message reçu deux fois ne s'applique pas deux fois. Acceptée seulement dans
  les 5 s (jamais en retard après une coupure) ; même effet qu'un +/− sur l'iPhone (consigne
  manuelle jusqu'au palier suivant ; en Zone 2 Auto, le pilotage FC est suspendu jusqu'à
  « Pilotage FC ») ; une vitesse hors des limites du tapis est refusée, la raison s'affiche ;
- pause ou arrêt sur l'iPhone → la montre suit (état en direct + commande de l'exercice) ;
- iPhone injoignable pendant un arrêt depuis la montre : l'exercice se termine et la montre
  demande d'arrêter le tapis avec son bouton ou la clé de sécurité ;
- aucune déconnexion ne provoque d'accélération ni de redémarrage : perte de FC → plus
  d'accélération et retour progressif à 4,5 km/h ; perte du tapis → pause, rien ne redémarre.

**Zones** : HealthKit ne donne pas accès aux zones personnalisées réglées dans l'app Exercice.
Foulée calcule par défaut les mêmes zones que l'Apple Watch (réserve cardiaque, FC max et de
repos lues dans Santé). Si vous avez modifié vos zones sur la montre, recopiez-les dans
*Réglages › FC max et zones › Partir de ces zones pour saisir mes seuils*. Les bornes sont
envoyées à la montre et mémorisées pour une séance sans iPhone.

**Doublons Santé** : la séance est enregistrée une seule fois — par la Watch si son exercice
tourne (l'iPhone n'écrit rien et ajoute ses métadonnées), sinon par l'iPhone (voir
[SANTE.md](SANTE.md)).

## 6. Ce qui est testé / à valider

Testé automatiquement (TreadCore, Linux et macOS) : segments exacts des 7 programmes et
validité sur le profil URTM047, empreinte de protocole, rampes, transitions par paliers (et
désactivation), filtre de FC, toutes les règles du pilote (accélération ≤ 1/min, maintien,
ralentissement, bornes, perte de FC, contrôle manuel, suspension), séance Zone 2 Auto complète
sur tapis simulé (FC simulée dépendant de la vitesse : > 50 % de la phase pilotée en zone 2),
programmes fixes jamais accélérés par la FC, statistiques par intervalle, récupération,
comparabilité et tendance Cardio Baseline, calcul des zones côté Watch identique à l'iPhone,
encodage des messages Watch.

À valider sur le matériel :
1. *Interval Run 9/11* en simulateur puis sur le tapis : vérifier les paliers 6 → 7 → 8 → 9 et
   9 → 8 → 7 → 6 → 5 dans le journal ; si le tapis accélère lui-même lentement, réduire ou
   désactiver les transitions progressives.
2. *Zone 2 Auto* avec la ceinture : retirer la ceinture 30 s pendant la phase pilotée →
   bandeau « FC indisponible », plus d'accélération, descente vers 4,5 km/h.
3. Watch : vérifier les 4 pages, *Pause* et *Arrêter* depuis la montre (le tapis doit
   s'arrêter), puis une seule séance dans Santé.
