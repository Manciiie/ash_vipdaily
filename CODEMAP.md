# CODEMAP — vip_gh

> Généré par `codemap.py` v2 : **ne pas modifier à la main**. Régénérer après chaque modification du code.
> Format : `nom` suivi du numéro de ligne → lire seulement les lignes utiles (Read avec offset).

**11 fichiers · 2318 lignes** · 9 lua · 1 sql · 1 html

## Ressources FiveM

- **vip_gh** (fx cerulean, v 2.3.2, lua54 yes)
  - partagé : `@ox_lib/init.lua`, `config.lua`, `locales/fr.lua`, `bridge/shared.lua`
  - client : `bridge/client.lua`, `client/main.lua`
  - serveur : `@oxmysql/lib/MySQL.lua`, `config_serveur.lua`, `bridge/server.lua`, `server/main.lua`
  - ui_page : `html/index.html`
  - dépendances : `ox_lib`, `oxmysql`

## ⚠ Points d'attention

- Callback `ash_vipdaily:server:action` déclaré `server/main.lua:1021` mais jamais appelé ici (code mort ou utilisé ailleurs)
- Callback `ash_vipdaily:server:ouvrir` déclaré `server/main.lua:974` mais jamais appelé ici (code mort ou utilisé ailleurs)
- Callback `ash_vipdaily:server:resume` déclaré `server/main.lua:1001` mais jamais appelé ici (code mort ou utilisé ailleurs)

## Liens entre fichiers

- `ash_vipdaily:client:notifier` : émis `server/main.lua:25` → écouté `client/main.lua:36`
- `ash_vipdaily:server:personnageCharge` : émis `client/main.lua:230` → écouté `server/main.lua:582`
- callback `ash_vipdaily:server:rappel` : déclaré `server/main.lua:990` ← appelé `client/main.lua:233`
- NUI `action` : JS `html/index.html:367`, `html/index.html:380` → Lua `client/main.lua:75`
- NUI `fermer` : JS `html/index.html:394`, `html/index.html:417` → Lua `client/main.lua:70`
- NUI action `fermer` : Lua `client/main.lua:65` → JS `html/index.html:409`
- NUI action `ouvrir` : Lua `client/main.lua:58` → JS `html/index.html:399`

## Fichiers

### config.lua — config · 53 l.
- clés de config : `Config.Langue` 5, `Config.Debug` 8, `Config.Framework` 11, `Config.Notifications` 17, `Config.Commande` 27, `Config.Touche` 28, `Config.Pnj` 33, `Config.RappelConnexion` 51

### config_serveur.lua — config · 158 l.
- clés de config : `Config.StaffSeulement` 7, `Config.AcePermission` 8, `Config.DelaiActions` 11, `Config.DelaiOuverture` 12, `Config.Vip` 19, `Config.HeureReinitialisation` 50, `Config.SerieStricte` 54, `Config.Recompenses` 64, `Config.MontantMax` 100, `Config.Bonus` 106, `Config.Rangs` 117, `Config.Boucliers` 129, `Config.Defis` 139, `Config.CoffreLegendaire` 148

### fxmanifest.lua — manifeste · 41 l.
- (aucun symbole)

### install.sql — 20 l.
- tables créées : `ash_vipdaily_joueurs` 3

### bridge/client.lua — client · 77 l.
- framework : QBCore, Qbox, Bridge
- exports utilisés : `qb-core:GetCoreObject` 11, `es_extended:getSharedObject` 13, `qbx_core:GetPlayerData` 25
- fonctions : `normaliserJob(job)` 16, `donneesBrutes()` 24, `estCharge()` 30, `Bridge.GetPlayerData()` 35, `Bridge.OnPlayerLoaded(cb)` 58, `Bridge.OnJobUpdate(cb)` 72
- threads : 1 (l. 66)

### bridge/server.lua — serveur · 141 l.
- framework : Qbox, Bridge
- exports utilisés : `qb-core:GetCoreObject` 14, `es_extended:getSharedObject` 16, `qbx_core:GetPlayer` 22, `qbx_core:GetMoney` 78, `qbx_core:AddMoney` 93, `qbx_core:RemoveMoney` 109, `qs-inventory:AddItem` 125, `ox_inventory:CanCarryItem` 127, `ox_inventory:AddItem` 128
- fonctions : `joueurBrut(source)` 21, `montantValide(montant)` 27, `Bridge.GetPlayer(source)` 33, `Bridge.HasJob(source, metiers, gradeMin)` 57, `Bridge.GetMoney(source, compte)` 69, `Bridge.AddMoney(source, compte, montant, raison)` 83, `Bridge.RemoveMoney(source, compte, montant, raison)` 98, `demarree(nom)` 118, `Bridge.AddItem(source, item, quantite)` 120

### bridge/shared.lua — partagé · 30 l.
- framework : Qbox, Bridge
- fonctions : `demarree(ressource)` 6, `detecter()` 11

### client/main.lua — client · 237 l.
- framework : ox_lib, Bridge
- écoute (events) : `ash_vipdaily:client:notifier` 36, `onResourceStop` 218
- émet → serveur : `ash_vipdaily:server:personnageCharge` 230
- callbacks appelés : `ash_vipdaily:server:rappel` 233
- NUI : callbacks reçus : `fermer` 70, `action` 75
- NUI : messages envoyés : `ouvrir` 58, `fermer` 65
- exports fournis : `GuiderVersPnj` 210
- exports utilisés : `ox_target:removeLocalEntity` 110, `ox_target:addLocalEntity` 145
- fonctions : `notifier(message, typeNotif, duree)` 13, `ouvrir()` 43, `fermer()` 61, `supprimerPed()` 105, `creerPed()` 117, `cacherTexte()` 156, `nearby()` 189, `onExit()` 201

### html/index.html — NUI · 422 l.
- NUI : callbacks envoyés au Lua : `action` 367, `action` 380, `fermer` 394, `fermer` 417
- NUI : actions reçues : `ouvrir` 399, `fermer` 409
- fonctions : `argent(n)` 91, `virgule(x)` 94, `pluriel(n, mot)` 95, `envoyer(nom, donnees = {})` 103, `fusionner(nouveau)` 112, `texte(id, valeur)` 117, `el(balise, classe, contenu)` 122, `icone(nom, taille)` 136, `puces(conteneur, items)` 150, `nbJours()` 160, `lot(jour)` 161, `valeur(l)` 162, `position()` 167, `uneCase(jour, p)` 178, `plateau()` 223, `coffre()` 243, `stats()` 286, `palier()` 294, `defis()` 322, `rendre()` 350, `attendre(ms)` 360
- styles : `style.css`
- script intégré : `<script>` 83

### locales/fr.lua — partagé · 43 l.
- fonctions : `_L(cle, ...)` 36

### server/main.lua — serveur · 1096 l.
- framework : ox_lib, Bridge
- écoute (events) : `ash_vipdaily:server:personnageCharge` 582, `onResourceStop` 1082, `playerDropped` 1087
- émet → client : `ash_vipdaily:client:notifier` 25
- callbacks déclarés : `ash_vipdaily:server:ouvrir` 974, `ash_vipdaily:server:rappel` 990, `ash_vipdaily:server:resume` 1001, `ash_vipdaily:server:action` 1021
- fonctions : `debug(...)` 15, `avertir(message)` 19, `notifier(source, message, typeNotif)` 24, `estStaff(source)` 28, `autorise(source)` 33, `pasTropRapide(source, historique, delai, prevenir)` 43, `logDiscord(titre, description, couleur)` 54, `signalerTentative(source, raison)` 74, `verifierConfig()` 83, `cleCompte(source)` 138, `idDiscord(source)` 145, `roleDiscordVip(source)` 151, `terminer(vip, erreur)` 164, `vipParRessource(source, forcer)` 199, `estVip(source, forcer)` 225, `dateLogique(joursAvant)` 267, `jour(decalageJours)` 272, `semaineCourante()` 277, `secondesAvantReinit()` 283, `indexRecompense(serie)` 289, `itemsAffichables(items)` 295, `listeRecompenses()` 304, `rangPour(serie)` 322, `tirerBonus()` 332, `bonusMax()` 344, `montantCoffre(base, multRang, bonus)` 351, `preparerBase()` 374, `attendreBase()` 455, `ligneVide()` 470, `personnagesDuCompte(source, personnageActuel)` 480, `ajouter(id)` 482, `ligneBrute(source, cle, personnageActuel)` 521, `ligneJoueur(source, cle, personnageActuel)` 556, `tempsSession(source)` 588, `enregistrerTemps(source, forcer)` 600, `serieActive(ligne)` 629, `serieSuivante(ligne)` 637, `progressionDefi(defi, ligne, source)` 643, `validerDefis(source, cle, ligne)` 652, `etat(source, joueur, cle, connu)` 686, `essayer(quoi, fonction, ...)` 764, `donnerRecompense(source, recompense, raison)` 771, `presDuPnj(source)` 817, `ouvrirCoffreDuJour(source, joueur, cle)` 830, `ouvrirCoffreLegendaire(source, joueur, cle)` 940
- tables SQL : `information_schema` 396, `ash_vipdaily_joueurs` 408, `information_schema` 418, `users` 501, `players` 505, `ash_vipdaily_joueurs` 539, `ash_vipdaily_joueurs` 543, `ash_vipdaily_joueurs` 842, `ash_vipdaily_joueurs` 866, `ash_vipdaily_joueurs` 944, `ash_vipdaily_joueurs` 953
- threads : 2 (l. 445, 619)
