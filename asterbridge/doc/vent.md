# Vent sur les ponts

Quatre opérateurs Fortran :

1. `CALC_VENT` (`op0055`) : vent statique de l'EN 1991-1-4 et de son annexe
   nationale française (profil de vitesse, pression de pointe, efforts sur
   tablier).
2. `CALC_RAFALE` (`op0062`) : réponse aux rafales sur base modale (spectres,
   cohérence, admittance, fond et résonance, valeur de pointe).
3. `CALC_FLOTTEMENT` (`op0064`) : flottement multimodal par la méthode p-k
   (Theodorsen ou dérivées de Scanlan).
4. `CALC_TOURBILLON` (`op0065`) : détachement tourbillonnaire de l'annexe E
   de l'EN 1991-1-4 (approche 1) et vitesse d'apparition du galop (E.2).

Tous produisent une table.

## Vent statique

```python
TV = CALC_VENT(
    ANNEXE="FR",                  # ou "EN" (valeurs recommandées)
    REGION="2",                   # ou VB_0 ; DOM : GUADELOUPE, MARTINIQUE, ...
    CATEGORIE_TERRAIN="IIIA",     # ou Z0 et Z_MIN
    PERIODE_RETOUR=100.0,         # ou C_PROB ; C_DIR, C_SEASON (1,0)
    C_O=1.0, OROGRAPHIE="MARQUEE",
    HAUTEUR=(10.0, 20.0),         # lignes de profil
    TABLIER=_F(NOM_CAS="VENT", Z_E=25.0, LARGEUR=12.0, D_TOT=3.0,
               COURBE="A", PENTE=0.0, ANGL_INCL=0.0),
)
```

- **Vitesse de référence** : v_b = c_dir c_season c_prob v_b,0 ; v_b,0 par
  région (annexe nationale : 22, 24, 26, 28 m/s ; DOM) ; c_prob par
  l'expression 4.2 (K = 0,15 pour l'annexe française, 0,2 sinon ; n = 0,5).
- **Profil** : c_r(z) = k_r ln(z/z_0) au-dessus de z_min, k_r de
  l'expression 4.5 ; v_m = c_r c_o v_b ; I_v = k_I / (c_o ln(z/z_0)) ;
  q_p = (1 + 7 I_v) ½ ρ v_m². Annexe française : k_I par la formule de
  l'annexe, I_v avec c_o pour une orographie marquée et sans c_o pour une
  orographie complexe ; ρ = 1,225 kg/m³ (1,25 pour les valeurs
  recommandées).
- **Tablier** (§8.3) : c_fx,0 lu sur la figure 8.3 (courbe a : tablier
  pendant la construction ou à garde-corps ajourés ; courbe b : autres
  cas), majoré pour la pente des âmes et réduit pour l'inclinaison du
  tablier ; par mètre de tablier : F_x = c_s c_d c_fx q_p(z_e) H_REF
  (`D_TOT` sert au rapport b/d, `H_REF` à l'aire de référence, par défaut
  `D_TOT`), F_z = c_f,z q_p b (vers le haut et vers le bas), moment
  F_z b/4 (§8.3.3), F_y = `C_LONG` F_x (§8.3.4 : 25 % pour un tablier à
  âmes pleines, 50 % pour un treillis).
- **Table** : une ligne `PROFIL` par hauteur et une ligne `TABLIER` par
  occurrence (Z, V_B, Q_B, C_R, V_M, I_V, Q_P, C_E, B_SUR_D, C_FX0, C_FX,
  F_X, F_Y, F_Z, M_X).
- **Alarmes** : b/d > 12 (hors figure 8.3), z > 200 m (hors domaine de
  l'EN 1991-1-4).

## Réponse aux rafales

```python
TR = CALC_RAFALE(
    MODE_MECA=MODES, AMOR_REDUIT=0.005, GROUP_MA="TABLIER",
    REGION="2", CATEGORIE_TERRAIN="II", DIRECTION=(1.0, 0.0, 0.0),
    LARGEUR=12.0, C_D=1.3, C_L=0.1, C_M=0.05, DC_L=3.0, DC_M=0.6,
    SPECTRE="EN", ADMITTANCE="SEARS", AEROELASTIQUE="OUI",
    OBSERVATION=_F(GROUP_NO="MILIEU", NOM_CMP=("DX", "DZ", "DRY")),
)
```

- **Tablier** : maillage filaire en `GROUP_MA` ; chaque segment est une
  bande de vent au niveau de son centre, avec la direction moyenne du vent
  `DIRECTION` (horizontale, normale au tablier).
- **Turbulence** : spectre longitudinal de l'annexe B de l'EN 1991-1-4
  (L(z) par B.1) ou de von Kármán ; turbulence verticale σ_w = `RAPP_I_W`
  σ_u et L_w = `RAPP_L_W` L_u ; cohérence exponentielle de Davenport entre
  bandes (`C_UY`, `C_UZ`, `C_WY`, `C_WZ`).
- **Efforts quasi stationnaires** : traînée, portance et moment par
  unité de longueur avec leurs pentes (`DC_D`, `DC_L`, `DC_M`) ;
  admittance quasi stationnaire, de Sears (exacte, fonctions de Bessel) ou
  de Liepmann.
- **Aéroélasticité** (`AEROELASTIQUE="OUI"`) : amortissement et raideur
  aérodynamiques quasi stationnaires ajoutés aux modes ; un mode instable
  arrête le calcul.
- **Intégration** : densité spectrale de la réponse intégrée en ln n par
  Gauss à trois points, maillage resserré autour de chaque fréquence propre.
- **Table** : par composante observée, σ, part de fond et part résonante,
  fréquence de passage ν, facteur de pointe k_p = √(2 ln νT) + 0,6/√(2 ln νT)
  (≥ 3, annexe B de l'EN 1991-1-4) et valeur de pointe.
- **Efforts de pointe** : une observation porte sur un champ par élément aux
  nœuds des modes (`NOM_CHAM="EFGE_ELNO"` ou `"SIEF_ELNO"`, calculé au
  préalable par `CALC_CHAMP` sur le `MODE_MECA`), aux nœuds `GROUP_NO` des
  mailles `GROUP_MA`, pour les composantes `NOM_CMP` du champ (`N`, `VY`,
  `VZ`, `MT`, `MFY`, `MFZ` pour une poutre). Chaque maille donne sa ligne
  (colonne `MAILLE`) : l'effort de pointe est obtenu directement par la
  combinaison des modes, sans distribution de charges statiques
  équivalentes.

```python
MODES = CALC_CHAMP(reuse=MODES, RESULTAT=MODES, MODELE=MO, CHAM_MATER=CM,
                   CARA_ELEM=CA, CONTRAINTE="EFGE_ELNO")
TR = CALC_RAFALE(..., OBSERVATION=(
    _F(GROUP_NO="MILIEU", NOM_CMP="DZ"),
    _F(NOM_CHAM="EFGE_ELNO", GROUP_MA="TRAVEE", GROUP_NO="MILIEU",
       NOM_CMP=("MFY", "VZ")),
))
```

## Flottement

```python
TF = CALC_FLOTTEMENT(
    MODE_MECA=MODES, AMOR_REDUIT=0.005, GROUP_MA="TABLIER", LARGEUR=20.0,
    MODELE_AERO="SCANLAN", TABLE_DERIVEES=DERIV,   # colonnes K, H1..H4, A1..A4
    VITESSE_MIN=20.0, VITESSE_MAX=120.0, NB_VITESSE=60,
)
```

- **Modèle aérodynamique** :
  - `THEODORSEN` : plaque plane de demi-corde b = B/2, axe élastique à
    `POSITION_AXE` demi-cordes en arrière du milieu de la corde, fonction
    de Theodorsen exacte (fonctions de Hankel) ;
  - `SCANLAN` : dérivées aéroélastiques H1*..H4*, A1*..A4* tabulées en
    fonction de la fréquence réduite K = Bω/U (interpolation linéaire,
    valeurs constantes hors de la table). Conventions : portance et
    déplacement h vers le bas, moment et rotation α à cabrer.
- **Méthode** : pour chaque vitesse, itération p-k sur chaque branche
  (problème aux valeurs propres complexe généralisé, LAPACK `zggev`) ;
  amortissement de branche −Re p / |p|. Le premier passage d'un
  amortissement à une valeur négative est affiné par dichotomie.
- **Table** : lignes `BRANCHE` (vitesse, mode d'origine, fréquence,
  amortissement, K) et une ligne `CRITIQUE` à la vitesse de flottement.
- **Alarmes** : instabilité dès `VITESSE_MIN` ; aucun flottement jusqu'à
  `VITESSE_MAX`.

## Détachement tourbillonnaire

```python
TT = CALC_TOURBILLON(
    MODE_MECA=MODES, NUME_ORDRE=(1, 2), AMOR_REDUIT=0.005,   # ou DECR_LOG
    GROUP_MA="TABLIER", NOM_CMP="DZ",       # composante perpendiculaire au vent
    LARGEUR=2.5,                            # b : dimension perpendiculaire au vent
    FORME="RECTANGLE", PROFONDEUR=12.0,     # ou FORME="CERCLE", ou STROUHAL et C_LAT0
    REGION="2", CATEGORIE_TERRAIN="II",     # ou VITESSE_MOY
    CORRELATION="VENTRE_MAX",               # ou "TOUS_VENTRES"
    DUREE_VIE=100.0,
)
```

- **Élément excité** : chaîne ouverte de segments (`GROUP_MA`) ; le mode est
  lu sur la composante `NOM_CMP`, normé à 1 à son maximum sur la chaîne,
  linéaire entre les noeuds.
- **Section** (tableaux E.1 et E.2, figures E.1 et E.2) : rectangle à angles
  vifs (St selon d/b entre 0,5 et 10, c_lat,0 = 1,1), cylindre circulaire
  (St = 0,18, c_lat,0 selon Re = b v_crit / ν), ou valeurs données.
- **Paramètres** : v_crit = b n / St (E.2) ; nombre de Scruton
  Sc = 2 δ_s m_e / (ρ b²) (E.4), δ_s = 2π ζ avec `AMOR_REDUIT` ; masse
  équivalente `MASSE_LINEIQUE` ou, par défaut, masse généralisée du mode normé
  divisée par ∫ Φ² sur la chaîne.
- **Amplitude** (approche 1, E.1.5.2) : y_F,max / b = K K_w c_lat / (St² Sc)
  (E.7), avec K (E.9) sur toute la chaîne, K_w (E.8, plafonné à 0,6) sur des
  longueurs de corrélation centrées aux ventres (le plus grand, ou tous),
  maintenues dans leur demi-onde, de longueur donnée par le tableau E.4 ;
  c_lat du tableau E.3 avec v_m au centre de chaque longueur (le plus grand
  retenu) ; point fixe à partir de L = 6 b.
- **Critère** (E.1) : si v_crit > 1,25 v_m au ventre principal, la ligne
  porte `ETUDE` = `NON` et aucune amplitude.
- **Effets** : force d'inertie F_w = m_e (2π n)² y_F,max au ventre (E.6) ;
  `COEF_MODE` = y_F,max / max|Φ| met à l'échelle le mode de `MODE_MECA`
  (déplacements et efforts du mode multipliés par ce coefficient) ; nombre de
  cycles (E.10) avec v_0 = 0,2 v_m, ε_0 = `EPS_0`, au moins `NB_CYCLES_MIN`.
- **Galop** (E.2) : v_CG = 2 Sc n b / a_G (E.18), a_G donné (`A_G`), lu
  dans le tableau E.7 pour un rectangle (1/3 ≤ d/b ≤ 2), sinon 10 ;
  `GALOP` = `OUI` si v_CG ≤ 1,25 v_m (E.19 non satisfait) ; `INTERACTION` =
  `OUI` si 0,7 < v_CG / v_crit < 1,5 (E.20 : avis spécialisé recommandé).
- **Table** : NUME_ORDRE, NB_VENTRES, ETUDE, FREQ, V_CRIT, V_M, ST, SC, M_E,
  C_LAT, K, K_W, L_CORR, ABSC_VENTRE, Y_F_MAX, F_W, COEF_MODE, NB_CYCLES,
  C_LAT0, A_G, V_CG, GALOP, INTERACTION.

## Limites

- Tablier filaire seul ; piles et câbles non chargés par le vent.
- `CALC_RAFALE` : efforts quasi stationnaires ; buffeting sans dérivées
  aéroélastiques instationnaires (à combiner avec `CALC_FLOTTEMENT` pour
  la stabilité) ; les efforts modaux des éléments sont ceux de `CALC_CHAMP`,
  sans la charge d'inertie intérieure à chaque élément (écart de l'ordre de
  (π h / ℓ)² / 12 sur le moment) ; aucune distribution de charges statiques
  équivalentes n'est produite.
- `CALC_FLOTTEMENT` : premier passage à l'instabilité seulement ;
  dérivées identiques pour toutes les bandes ; la divergence statique
  (racine de fréquence nulle) n'est pas recherchée.
- `CALC_TOURBILLON` : approche 1 seulement (l'approche 2, E.1.5.3, vise les
  consoles de type cheminée) ; section constante le long de la chaîne ;
  intégrales sur l'interpolation linéaire du mode (écart de l'ordre de
  (π h / ℓ)² / 12 pour une demi-onde de longueur ℓ et des éléments de
  longueur h) ; le choix de l'approche par l'annexe nationale n'est pas
  appliqué.
