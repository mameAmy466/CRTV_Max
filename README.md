# CRTV Max — application Smart TV (Flutter)

Application Android TV / Google TV de la CRTV, alimentée par l'**API TVE v3**
([docs](https://tveapi.acan.group/v3/docs)) avec le code groupe **`lacrtv`**.

## Écrans

| Écran | Données API |
|---|---|
| Splash (logo, réseaux sociaux, www.crtv.cm) | `GET /groups/lacrtv`, `/channels?include=now` |
| Accueil : à la une (direct), directs TV, actualités + ticker, pub, Replay TV, capsules, promos | `/channels?include=now`, `/shows/{slug}`, `/news`, `/ads?placement=web`, `/videos`, `/shorts` (repli : `/videos?category=crtv-inside`), `/shows?featured=true` |
| Les directs : aperçu intégré + « Nos chaînes en direct » | `/channels/{slug}/live` |
| Audios : « Replay Radio », lecteur audio intégré, radios en direct | `/audios`, `/channels?kind=radio` |
| Infos : filtres par catégorie, grille + aperçu de l'article | `/news-categories`, `/news`, `/news/{slug}` |
| Vidéos & replays : filtres, « Reprendre la lecture », rangées par catégorie | `/categories?has=videos`, `/videos?category=` |
| Fiche replay : Reprendre à… / Depuis le début, autres éditions | `/videos?show=`, `/videos/{slug}/playback` |
| Fiche émission | `/shows/{slug}`, `/videos?show=`, `/audios?show=` |
| Guide TV (7 jours, par chaîne) | `/schedule?channel=&date=` |
| Recherche (clavier virtuel) | `/search?q=` |
| Réglages | local (`shared_preferences`) |
| Lecteur plein écran (±10 s, LIVE, reprise) | URLs de lecture signées, récupérées juste avant la lecture |

## Lancer

```bash
flutter pub get
flutter run -d <android-tv>        # ou émulateur Android TV
```

Le groupe et l'URL de l'API sont configurables :

```bash
flutter run --dart-define=TVE_GROUP=lacrtv --dart-define=TVE_BASE_URL=https://tveapi.acan.group/v3
```

## Notes

- Toute l'UI est dessinée sur un canevas 1920×1080 mis à l'échelle (`ScaledCanvas`).
- Navigation 100 % télécommande : flèches = focus, OK/Entrée = valider, Retour = remonter
  vers la barre d'onglets puis quitter.
- Logo du splash : déposer le PNG transparent dans `assets/images/crtv_logo.png` pour
  qu'il s'affiche hors-ligne ; sinon il est chargé depuis l'API.
- La lecture HLS utilise `video_player` (ExoPlayer sur Android). Dans un navigateur
  desktop (hors Safari) le HLS n'est pas lu : l'aperçu affiche « Aperçu indisponible ».
