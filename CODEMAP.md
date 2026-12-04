# CODEMAP — vip_gh

> Généré par `codemap.py` v2 : **ne pas modifier à la main**. Régénérer après chaque modification du code.
> Format : `nom` suivi du numéro de ligne → lire seulement les lignes utiles (Read avec offset).

**11 fichiers · 2372 lignes** · 9 lua · 1 sql · 1 html

## Ressources FiveM

- **vip_gh** (fx cerulean, v 2.3.3, lua54 yes)
  - partagé : `@ox_lib/init.lua`, `config.lua`, `locales/fr.lua`, `bridge/shared.lua`
  - client : `bridge/client.lua`, `client/main.lua`
  - serveur : `@oxmysql/lib/MySQL.lua`, `config_serveur.lua`, `bridge/server.lua`, `server/main.lua`
  - ui_page : `html/index.html`
  - dépendances : `ox_lib`, `oxmysql`

## ⚠ Points d'attention

- Callback `ash_vipdaily:server:action` déclaré `server/main.lua:1071` mais jamais appelé ici (code mort ou utilisé ailleurs)
- Callback `ash_vipdaily:server:ouvrir` déclaré `server/main.lua:1020` mais jamais appelé ici (code mort ou utilisé ailleurs)
- Callback `ash_vipdaily:server:resume` déclaré `server/main.lua:1047` mais jamais appelé ici (code mort ou utilisé ailleurs)

## Liens entre fichiers

- `ash_vipdaily:client:notifier` : émis `server/main.lua:25` → écouté `client/main.lua:36`
- `ash_vipdaily:server:personnageCharge` : émis `client/main.lua:232` → écouté `server/main.lua:592`
- callback `ash_vipdaily:server:rappel` : déclaré `server/main.lua:1036` ← appelé `client/main.lua:235`
- NUI `action` : JS `html/index.html:368`, `html/index.html:381` → Lua `client/main.lua:75`
- NUI `fermer` : JS `html/index.html:395`, `html/index.html:418` → Lua `client/main.lua:70`
- NUI action `fermer` : Lua `client/main.lua:65` → JS `html/index.html:410`
- NUI action `ouvrir` : Lua `client/main.lua:58` → JS `html/index.html:400`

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

### client/main.lua — client · 239 l.
- framework : ox_lib, Bridge
- écoute (events) : `ash_vipdaily:client:notifier` 36, `onResourceStop` 220
- émet → serveur : `ash_vipdaily:server:personnageCharge` 232
- callbacks appelés : `ash_vipdaily:server:rappel` 235
- NUI : callbacks reçus : `fermer` 70, `action` 75
- NUI : messages envoyés : `ouvrir` 58, `fermer` 65
- exports fournis : `GuiderVersPnj` 212
- exports utilisés : `ox_target:removeLocalEntity` 110, `ox_target:addLocalEntity` 145
- fonctions : `notifier(message, typeNotif, duree)` 13, `ouvrir()` 43, `fermer()` 61, `supprimerPed()` 105, `creerPed()` 117, `cacherTexte()` 156, `nearby()` 189, `onExit()` 203

### html/index.html — NUI · 423 l.
- NUI : callbacks envoyés au Lua : `action` 368, `action` 381, `fermer` 395, `fermer` 418
- NUI : actions reçues : `ouvrir` 400, `fermer` 410
- fonctions : `argent(n)` 91, `virgule(x)` 94, `pluriel(n, mot)` 95, `envoyer(nom, donnees = {})` 103, `fusionner(nouveau)` 112, `texte(id, valeur)` 117, `el(balise, classe, contenu)` 122, `icone(nom, taille)` 136, `puces(conteneur, items)` 150, `nbJours()` 160, `lot(jour)` 161, `valeur(l)` 162, `position()` 167, `uneCase(jour, p)` 178, `plateau()` 223, `coffre()` 243, `stats()` 287, `palier()` 295, `defis()` 323, `rendre()` 351, `attendre(ms)` 361
- styles : `style.css`
- script intégré : `<script>` 83

### locales/fr.lua — partagé · 43 l.
- fonctions : `_L(cle, ...)` 36

### server/main.lua — serveur · 1147 l.
- framework : ox_lib, Bridge
- écoute (events) : `ash_vipdaily:server:personnageCharge` 592, `onResourceStop` 1132, `playerDropped` 1137
- émet → client : `ash_vipdaily:client:notifier` 25
- callbacks déclarés : `ash_vipdaily:server:ouvrir` 1020, `ash_vipdaily:server:rappel` 1036, `ash_vipdaily:server:resume` 1047, `ash_vipdaily:server:action` 1071
- fonctions : `debug(...)` 15, `avertir(message)` 19, `notifier(source, message, typeNotif)` 24, `estStaff(source)` 28, `autorise(source)` 33, `pasTropRapide(source, historique, delai, prevenir)` 43, `logDiscord(titre, description, couleur)` 54, `signalerTentative(source, raison, motif)` 77, `verifierConfig()` 93, `cleCompte(source)` 148, `idDiscord(source)` 155, `roleDiscordVip(source)` 161, `terminer(vip, erreur)` 174, `vipParRessource(source, forcer)` 209, `estVip(source, forcer)` 235, `dateLogique(joursAvant)` 277, `jour(decalageJours)` 282, `semaineCourante()` 287, `secondesAvantReinit()` 293, `indexRecompense(serie)` 299, `itemsAffichables(items)` 305, `listeRecompenses()` 314, `rangPour(serie)` 332, `tirerBonus()` 342, `bonusMax()` 354, `montantCoffre(base, multRang, bonus)` 361, `preparerBase()` 384, `attendreBase()` 465, `ligneVide()` 480, `personnagesDuCompte(source, personnageActuel)` 490, `ajouter(id)` 492, `ligneBrute(source, cle, personnageActuel)` 531, `ligneJoueur(source, cle, personnageActuel)` 566, `tempsSession(source)` 598, `enregistrerTemps(source, forcer)` 610, `serieActive(ligne)` 639, `serieSuivante(ligne)` 647, `progressionDefi(defi, ligne, source)` 653, `validerDefis(source, cle, ligne)` 662, `etat(source, joueur, cle, connu)` 696, `essayer(quoi, fonction, ...)` 776, `donnerRecompense(source, recompense, raison)` 783, `presDuPnj(source)` 829, `ouvrirCoffreDuJour(source, joueur, cle)` 842, `rendreJour()` 898, `ouvrirCoffreLegendaire(source, joueur, cle)` 980
- tables SQL : `information_schema` 406, `ash_vipdaily_joueurs` 418, `information_schema` 428, `users` 511, `players` 515, `ash_vipdaily_joueurs` 549, `ash_vipdaily_joueurs` 553, `ash_vipdaily_joueurs` 854, `ash_vipdaily_joueurs` 878, `ash_vipdaily_joueurs` 910, `ash_vipdaily_joueurs` 984, `ash_vipdaily_joueurs` 993
- threads : 2 (l. 455, 629)
