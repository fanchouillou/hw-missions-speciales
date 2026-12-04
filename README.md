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

## Sondages du samedi (workflow `sondages.yml`, depuis le 05/12/2026)
Chaque vendredi 02:00 UTC (filet 08:00 UTC), `hw-sondages-samedi.ps1` publie par le bot "Lecteur Patriotes"
2 sondages natifs Discord dans #jour-6-forts-et-guerre : forts samedi 11h (choix unique) et guerre de
guilde samedi 3h / 9h / 17h (choix multiples). Rien si le bot a deja poste un sondage depuis moins de 36 h.
- `LECTEUR_BOT_TOKEN` : deja en place (droits voir/ecrire/sondages poses sur ce salon le 05/12/2026)
