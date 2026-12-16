# UMA

## Platvorm

- Minimaalne süsteem on macOS 26.0. Toetame ainult Apple Siliconit (arm64).
- Intel (x86_64) pole toetatud. Kontrolli Xcode’i, SwiftPM-i ja pakendamise seadete kooskõla.

## Iga etapi lõpus

1. Kontrolli muudatusi ja käivita asjakohased testid. Väldi päris ketaste lahtiühendamist ilma kasutaja loata.
2. Suurenda versiooni ja järgunumbrit üks kord. Hoia VERSION, BUILD_NUMBER ja Config/Version.xcconfig kooskõlas. Arvesta, et package_app.sh suurendab neid automaatselt.
3. Lisa commit’i ainult etapi muudatused. Loo samale commit’ile annoteeritud Git-silt kujul vX.Y.Z.
4. Tee git push GitHubi nii harule kui ka versioonisildile. Kontrolli, et mõlemad viitavad GitHubis õigele commit’ile. Teata kasutajale versioon ja võimalikud tõrked.
