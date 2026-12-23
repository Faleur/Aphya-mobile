# APHYA — application mobile

Application Flutter d'APHYA pour les patients et les professionnels de santé
(médecins, pharmacies). Elle travaille avec le serveur APHYA
([aphya_project](https://github.com/Faleur/aphya_project)) via son API
`/api/mobile/`.

**Sortie officielle : 7 avril 2027**, Journée mondiale de la santé, début des
3 mois gratuits.

---

## Sommaire

1. [Ce qu'il faut installer](#1-ce-quil-faut-installer)
2. [Installation](#2-installation)
3. [Connexion au serveur](#3-connexion-au-serveur)
4. [Lancer l'application](#4-lancer-lapplication)
5. [Vérifications](#5-vérifications)
6. [Organisation du code](#6-organisation-du-code)
7. [Écrans](#7-écrans)
8. [Profils et inscription](#8-profils-et-inscription)
9. [Sécurité](#9-sécurité)
10. [Identité visuelle](#10-identité-visuelle)
11. [Publier une version](#11-publier-une-version)

---

## 1. Ce qu'il faut installer

- Flutter (canal stable) avec Dart 3.10 ou plus récent
- Android Studio (émulateur Android) et/ou Xcode (iPhone, sur Mac)
- Le serveur APHYA qui tourne (voir le README d'aphya_project)

## 2. Installation

```bash
git clone https://github.com/Faleur/Aphya-mobile.git
cd Aphya-mobile/aphya
flutter pub get
```

Le projet Flutter est dans le dossier `aphya/`.

## 3. Connexion au serveur

L'application lit toutes ses données sur l'API mobile du serveur. Sans réglage,
elle choisit l'adresse toute seule :

| Où tourne l'application | Adresse utilisée |
|---|---|
| Navigateur (`flutter run -d chrome`) | la machine qui affiche la page, port 8000 |
| Émulateur Android | `http://10.0.2.2:8000` (l'ordinateur qui fait tourner l'émulateur) |
| Autres (simulateur iPhone, bureau) | `http://localhost:8000` |

Sur un **vrai téléphone**, donnez l'adresse de l'ordinateur sur le Wi-Fi
(le serveur doit être lancé avec `runserver 0.0.0.0:8000`) :

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000
```

Pour un serveur en ligne :

```bash
flutter run --dart-define=API_BASE_URL=https://votre-serveur.example
```

Si le serveur ne répond pas, l'application affiche l'adresse qu'elle a
essayée : vérifiez qu'elle est juste et que le serveur est démarré.

## 4. Lancer l'application

```bash
cd aphya
flutter run                  # appareil ou émulateur branché
flutter run -d chrome        # dans le navigateur
```

Les comptes se créent depuis l'application (patient) ou sur le site
(professionnels). L'administration se fait **sur le site** (`/login/`, compte
créé avec `python manage.py ensure_admin` côté serveur).

## 5. Vérifications

```bash
cd aphya
flutter analyze              # 0 erreur, 0 avertissement attendus
```

## 6. Organisation du code

| Dossier (`aphya/lib/`) | Contenu |
|---|---|
| `main.dart` | Démarrage, thème, saisie clavier (AltGr, chiffres AZERTY) |
| `api/` | Client HTTP (jetons, renouvellement, erreurs en français), adresse du serveur |
| `models/` | Objets de données |
| `components/` | Éléments réutilisables (champs, boutons, animations, illustrations) |
| `views/` | Écrans, rangés par espace (auth, home, core, pharma, doctor, pharmacy, cycle…) |
| `utils/` | Couleurs, saisie clavier, outils |

| Autres dossiers | Contenu |
|---|---|
| `aphya/assets/` | Polices et illustrations (tout est local, rien n'est chargé depuis Internet) |
| `aphya/tool/` | Génération des icônes |

## 7. Écrans

- **Patient** : accueil, Aphya Core (dossier médical modifiable), AphyaPharma
  (réservation, paiement au retrait), Aphya Find, Aphya Bot, commandes, suivi
  du cycle, traitements et rappels, carte d'urgence, messagerie.
- **Médecin** : ordonnances (rédaction, annulation), patients et leur dossier,
  messages.
- **Pharmacie** : commandes (encaissement, remise, annulation), caisse,
  ordonnance par code, stock et lots.
- **Médecin ou pharmacie pas encore validé** : dossier d'agrément et clé d'activation.

## 8. Profils et inscription

L'inscription se fait en slides ; les questions viennent du serveur et
s'adaptent au profil et aux réponses.

| Profil | Inscription |
|---|---|
| Patient | Ouverte dans l'application |
| Médecin, Pharmacie | Questions dans l'application, puis dossier d'agrément sur le site |
| Urgences, Banque de sang | **Pas encore ouverte** : marqués « Bientôt », message « Service pas disponible pour le moment » |

Pour ouvrir un de ces profils : enlever `available: false` dans
`lib/views/auth/register_view.dart` (et le retirer de `UNAVAILABLE_ROLES` côté serveur).

**Profils famille** (`lib/views/family/`) : « Moi › Ma famille » ou l'icône de
changement de profil sur l'accueil. Le patient ajoute un enfant ou un proche et
passe sur son dossier ; tous les écrans suivent, car `ApiClient` envoie l'en-tête
`X-Aphya-Profile`. Le bandeau « Revenir à moi » ramène au titulaire.

## 9. Sécurité

- En version publiée (`--release`), l'application refuse toute adresse en
  `http://` : seule une adresse `https://` est acceptée (sauf `localhost`).
- Les jetons de connexion sont gardés dans le stockage sécurisé du téléphone
  (Keychain sur iOS, Keystore sur Android), jamais en clair.
- Le jeton d'accès dure 15 minutes et se renouvelle automatiquement. La session
  est révoquée par le serveur au changement de mot de passe et à la déconnexion.
- La connexion suit les règles du site : nombre d'essais limité, vérification
  de l'e-mail, code de double authentification, comptes pros validés seulement.
- Aucun mot de passe ni clé n'est écrit dans le code.

## 10. Identité visuelle

- Icône et écran de démarrage (Android, iOS) : cœur et pouls blancs sur le bleu
  APHYA. Pour les régénérer : `cd aphya && python3 tool/generate_icons.py .`
  (Pillow requis).
- Au lancement, le cœur bat et le pouls se trace ; le même cœur animé remplace
  les roues de chargement.
- Connexion : « Patient / Professionnel », numéro +243 ou e-mail.
- Application entièrement en français (calendriers compris).

## 11. Publier une version

```bash
cd aphya
flutter build apk --release --dart-define=API_BASE_URL=https://votre-serveur.example
flutter build ipa --release --dart-define=API_BASE_URL=https://votre-serveur.example
```

Sans `API_BASE_URL` en `https://`, la version publiée refuse de se connecter.
