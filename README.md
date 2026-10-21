# Filet des missions speciales Hero Wars (Patriotes Francais)

Toutes les heures, lit les missions speciales annoncees sur le Telegram officiel Nexters et les poste
dans #missions-secretes-codes du Discord des Patriotes si le relais officiel les a sautees
(message supprime des que le relais officiel arrive).

Secrets du depot (Settings > Secrets and variables > Actions) :
- `LECTEUR_BOT_TOKEN` : jeton du bot Discord "Lecteur Patriotes" (lecture du salon)
- `MISSIONS_WEBHOOK_URL` : lien du webhook "Les Patriotes Francais" du salon

## Nouveaux codes (job `codes`, depuis le 21/10/2026)
Toutes les heures, `hw-codes-nouveaux.ps1` ajoute au message de #codes-actifs tout code annonce sur le
Telegram Nexters depuis moins de 48 h et absent du message, avec une alerte @everyone.
- `CODES_WEBHOOK_URL` : lien du webhook du salon #codes-actifs
