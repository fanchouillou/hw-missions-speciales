# hw-sondages-samedi.ps1
# Sondages de presence du SAMEDI (jour 6) dans #jour-6-forts-et-guerre des Patriotes (FM, 05/12/2026).
# Remplace les evenements Apollo (illisibles pour la guilde, libelles en anglais, options perso payantes).
# Publie 2 SONDAGES NATIFS Discord par le bot "Lecteur Patriotes" (droits voir/ecrire/sondages poses
# sur le salon le 05/12/2026) :
#   1. Forts samedi 11h : Present / Pas dispo / Je ne participe pas, je mets un bouclier (choix unique)
#   2. Guerre de guilde samedi : 3h / 9h / 17h / bouclier (choix multiples)
# Lance par GitHub Actions le vendredi (02:00 UTC = 3h Paris en hiver, + filet 08:00 UTC).
# SANS ETAT : si le bot a deja poste un sondage dans le salon depuis moins de $SkipHours, ne fait rien.
# Secret : LECTEUR_BOT_TOKEN (variable d'environnement), sinon discord-lecteur-patriotes.json { bot_token }.
# ASCII only : accents et emojis en echappements JSON \uXXXX.

param(
    [switch]$DryRun,
    [int]$SkipHours = 36,
    [int]$DurationHours = 48
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ChannelId = '1578386661027483708'

$token = $env:LECTEUR_BOT_TOKEN
if (-not $token) {
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
    $f = Join-Path $homeDir '.claude\secrets\discord-lecteur-patriotes.json'
    $j = Get-Content $f -Raw | ConvertFrom-Json
    $token = ($j.PSObject.Properties | Where-Object { $_.Name -match 'token' } | Select-Object -First 1).Value
}
if (-not $token) { throw 'Jeton du bot introuvable' }
$h = @{ Authorization = "Bot $token"; 'User-Agent' = 'DiscordBot (x, 1)' }
$api = "https://discord.com/api/v10/channels/$ChannelId/messages"

# Anti-doublon : un sondage du bot recent dans le salon ?
$me = Invoke-RestMethod 'https://discord.com/api/v10/users/@me' -Headers $h
$recent = Invoke-RestMethod "$api`?limit=30" -Headers $h
$limit = (Get-Date).ToUniversalTime().AddHours(-$SkipHours)
$deja = @($recent | Where-Object { $_.author.id -eq $me.id -and $_.poll -and ([datetime]$_.timestamp).ToUniversalTime() -gt $limit })
if ($deja.Count -gt 0) { Write-Output "Deja publie ($($deja.Count) sondage(s) du bot depuis moins de $SkipHours h) : rien a faire."; exit 0 }

$shield = '{"name":"\ud83d\udee1\ufe0f"}'
$forts = @"
{"poll":{"question":{"text":"\ud83c\udff0 Forts samedi \u00e0 11h : tu seras l\u00e0 ?"},
"answers":[
{"poll_media":{"text":"Pr\u00e9sent","emoji":{"name":"\u2705"}}},
{"poll_media":{"text":"Pas dispo","emoji":{"name":"\u274c"}}},
{"poll_media":{"text":"Je ne participe pas, je mets un bouclier","emoji":$shield}}
],"duration":$DurationHours,"allow_multiselect":false,"layout_type":1},
"allowed_mentions":{"parse":[]}}
"@
$gdg = @"
{"poll":{"question":{"text":"\u2694\ufe0f Guerre de guilde samedi : \u00e0 quelle(s) heure(s) seras-tu l\u00e0 ?"},
"answers":[
{"poll_media":{"text":"3h","emoji":{"name":"\ud83c\udf19"}}},
{"poll_media":{"text":"9h","emoji":{"name":"\u2600\ufe0f"}}},
{"poll_media":{"text":"17h","emoji":{"name":"\ud83c\udf06"}}},
{"poll_media":{"text":"Je ne participe pas, je mets un bouclier","emoji":$shield}}
],"duration":$DurationHours,"allow_multiselect":true,"layout_type":1},
"allowed_mentions":{"parse":[]}}
"@

foreach ($body in @($forts, $gdg)) {
    if ($DryRun) { Write-Output $body; continue }
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $r = Invoke-RestMethod $api -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body $bytes
    Write-Output "Publie : message $($r.id)"
}
