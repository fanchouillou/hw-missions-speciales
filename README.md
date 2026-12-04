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

## Sondages de presence (workflow `sondages.yml`, toutes les 5 min, depuis le 05/12/2026)
Un general (ou un admin) ecrit `fort` ou `guerre` dans le salon prive #reglages-sondages. Au passage suivant (5 min),
`hw-sondages-samedi.ps1` publie par le bot "Lecteur Patriotes" un sondage natif dans #jour-6-forts-et-guerre,
avec mention @Membre : 8 horaires cochables (3h 9h 10h 11h 14h 15h 16h 17h) + bouclier. L'ordre traite
recoit la reaction OK du bot. Un ordre de plus de 6 h est ignore.
- `LECTEUR_BOT_TOKEN` : deja en place
