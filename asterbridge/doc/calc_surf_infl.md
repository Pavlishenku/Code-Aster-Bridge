# CALC_SURF_INFL

Surfaces d'influence d'une structure linéaire (dalle, coques, grillage de
poutres) pour une force unitaire posée sur chaque noeud d'une grille du tablier.
Deux méthodes :

- **directe** (sans `EFFET`) : une résolution par noeud de la grille, tous les
  champs conservés ;
- **adjointe** (`EFFET`) : une résolution par effet, quel que soit le nombre de
  noeuds de la grille ; à préférer pour un tablier en coques.

## Méthode directe

Même calcul que `CALC_LIGNE_INFL` (opérateur Fortran `op0198` commun) : une
seule factorisation, une résolution par position de la force, déplacements
(`DEPL`) et réactions (`REAC_NODA`) stockés dans un `evol_elas`. Seule
différence : `INST` est le **rang** du noeud chargé dans le groupe
`GROUP_NO` (1, 2, …), et non une abscisse curviligne. L'ordre du groupe est
libre ; les noeuds n'ont pas à former un chemin.

Une surface d'influence est une fonction du rang extraite par
`RECU_FONCTION` (déplacement, réaction) ou après `CALC_CHAMP` (efforts
généralisés `EFGE_ELNO`). `CALC_TRAFIC` y associe les coordonnées des
noeuds du même groupe pour placer les charges (mot-clé `SURFACE_INFL`).

```python
SURF = CALC_SURF_INFL(
    MATR_RIGI=RIGI,          # appuis dualisés (AFFE_CHAR_MECA)
    CHAM_MATER=CHMAT,
    CARA_ELEM=CARA,
    GROUP_NO="GRILLE",       # noeuds chargés, rang = position dans le groupe
    DIRECTION=(0.0, 0.0, -1.0),
)
WC = RECU_FONCTION(RESULTAT=SURF, NOM_CHAM="DEPL", NOM_CMP="DZ", GROUP_NO="C")
```

## Méthode adjointe (`EFFET`)

Un effet E est une forme linéaire du déplacement, E = g·u. Par réciprocité, sa
surface d'influence est le déplacement, dans la direction `DIRECTION`, de la
solution a = K⁻¹g sous le chargement conjugué g (Saiki, J. JSCE A1 78(3), 2022 ;
Jepsen et Damkilde, Adv. Eng. Softw. 120, 2018). g est obtenu par le calcul
élémentaire `EFGE_ELNO` de code_aster sous chaque déplacement nodal unitaire des
mailles de l'effet : la surface redonne donc `EFGE_ELNO` à l'arrondi près, pour
tout élément qui calcule ce champ.

```python
SURF = CALC_SURF_INFL(
    MATR_RIGI=RIGI, CHAM_MATER=CHMAT, CARA_ELEM=CARA, GROUP_NO="GRILLE",
    EFFET=(
        _F(NOM="MXC", NOM_CHAM="EFGE", GROUP_MA="DALLE", GROUP_NO="C", NOM_CMP="MXX"),
        _F(NOM="SIG", NOM_CHAM="SIGM", GROUP_MA="DALLE", GROUP_NO="C",
           NIVE_COUCHE="INF", NOM_CMP="SIXX"),
        _F(NOM="HS", NOM_CHAM="POINT_CHAUD", GROUP_MA="AME", ORIGINE=(12.0, 0.0, -0.3),
           DIRECTION=(0.0, 0.0, -1.0), NIVE_COUCHE="SUP", EXTRAPOLATION="FIN"),
        _F(NOM="MF", NOM_CHAM="COUPE", GROUP_MA="GAUCHE", GROUP_NO="COUPE",
           POINT=(12.0, 0.0, -0.8), NOM_CMP="MFY"),
    ),
)
ETA = RECU_FONCTION(TABLE=SURF, PARA_X="INST", PARA_Y="MF")
TRAF = CALC_TRAFIC(SURFACE_INFL=_F(FONCTION=ETA, NOM="MF", MAILLAGE=MA, GROUP_NO="GRILLE"), CHARGE=...)
```

La commande produit une table : `INST` (rang du noeud), `ABSC`, `COOR_X`,
`COOR_Y`, `COOR_Z` et une colonne par effet, que `RECU_FONCTION` transmet à
`CALC_TRAFIC`.

| `NOM_CHAM` | Effet |
|---|---|
| `DEPL`, `REAC_NODA` | déplacement ou réaction d'un noeud |
| `EFGE` | effort généralisé en un noeud, moyenne sur les mailles de `GROUP_MA` qui le portent |
| `SIGM` | contrainte `SIXX`, `SIYY` ou `SIXY` en face `SUP`, `MOY` ou `INF`, même moyenne |
| `POINT_CHAUD` | contrainte structurale au pied d'un cordon |
| `COUPE` | résultante dans une section coupée |

### Contraintes aux faces (`SIGM`)

σ = N/t + 12 (M − e N) z / t³, avec z = ± t/2 et e l'excentrement `EXCENTREMENT` : ce
sont les contraintes de la coque homogène, dans le repère d'`EFGE_ELNO`.

### Contrainte au point chaud (`POINT_CHAUD`)

Contrainte normale selon `DIRECTION` (du pied du cordon `ORIGINE` vers la plaque
étudiée, dans son plan), lue sur la face `NIVE_COUCHE` à deux ou trois distances
et extrapolée au pied du cordon. `GROUP_MA` ne contient que la plaque étudiée.

| `EXTRAPOLATION` | Points de lecture | Formule |
|---|---|---|
| `FIN` (défaut) | 0,4 t ; 1,0 t | 1,67 σ₁ − 0,67 σ₂ |
| `QUADRATIQUE` | 0,4 t ; 0,9 t ; 1,4 t | 2,52 σ₁ − 2,24 σ₂ + 0,72 σ₃ |
| `GROSSIER` | 0,5 t ; 1,5 t | 1,5 σ₁ − 0,5 σ₂ |

`DISTANCE` impose d'autres points de lecture. Entre les noeuds, la contrainte est
interpolée par les fonctions de forme de la maille. Le maillage doit suivre les
recommandations de l'IIW : mailles de l'ordre de 0,4 t au pied du cordon pour
`FIN`, de t pour `GROSSIER`.

`POST_POINT_CHAUD` calcule les mêmes effets (`EFGE`, `SIGM`, `POINT_CHAUD`) sur un
résultat existant qui porte `EFGE_ELNO`, à chaque instant :

```python
T = POST_POINT_CHAUD(RESULTAT=RES, EFFET=_F(NOM="HS", NOM_CHAM="POINT_CHAUD", ...))
```

### Résultante dans une section coupée (`COUPE`)

`GROUP_NO` contient tous les noeuds de la coupe, qui suit les bords des mailles ;
`GROUP_MA`, la partie de la structure située d'un côté. Le résultat est le torseur
en `POINT` des efforts exercés sur `GROUP_MA` par le reste de la structure, dans
les axes `AXE_X`, `AXE_Y` (défaut : axes globaux) : N, VY, VZ, MT, MFY, MFZ. Avec
`GROUP_MA` du côté des abscisses inférieures, c'est la convention des poutres de
code_aster. Coques, poutres et barres traversant la coupe sont comprises ; le
maillage n'est pas découpé. Une charge posée sur un noeud de la coupe compte du
côté opposé à `GROUP_MA`.

## Singularité au droit du point visé

La surface d'influence d'un moment est singulière au droit du point visé : le
moment y croît comme le logarithme de la distance à la charge, celle d'un effort
tranchant comme son inverse (Timoshenko et Woinowsky-Krieger, *Theory of Plates
and Shells*, charge concentrée). La valeur calculée au noeud visé et sur ses
voisins n'a donc pas de limite : elle augmente quand on affine le maillage. La
flèche, elle, converge.

Conséquences pour le trafic :

- **effets locaux** (moment ou contrainte sous une roue, dalle orthotrope) :
  placer les roues avec leur empreinte (`EMPREINTE='OUI'` de `CALC_TRAFIC`), qui
  intègre la surface sur une aire ; la singularité logarithmique est
  intégrable, et le résultat converge ;
- mailler le voisinage du point visé avec au moins deux à trois mailles par côté
  d'empreinte (ordre de grandeur, à vérifier en affinant une fois) ;
- ne pas retenir l'effet d'une force ponctuelle posée sur le point visé ;
- **effets globaux** (section coupée, réactions, flèches) : ces précautions ne
  sont pas nécessaires.

## Coût

Méthode directe : une résolution par noeud de la grille, par blocs de seconds
membres (MUMPS), tous les champs étant conservés ; limiter la grille à la zone
roulable. Méthode adjointe : une résolution par effet et quelques calculs
élémentaires sur les mailles de l'effet.

## Limites

- Comportement linéaire ; sur une rigidité tangente, `EFGE` et `SIGM` négligent la
  variation de repère (voir `calc_matr_tang.md`).
- `SIGM` et `POINT_CHAUD` : coques homogènes, à épaisseur constante par maille.
- Coques `DKT` excentrées (`EXCENTREMENT`) : l'effort normal d'`EFGE_ELNO` est
  constant par maille ; `SIGM` suit ce champ et ne rejoint `SIEF_ELNO` qu'en
  affinant le maillage.
- `COUPE` : la rigidité de rotation dans le plan des éléments `DKT`, fictive et non
  invariante, laisse un résidu sur les moments (≤ 1e-5 m pour une force unitaire,
  1e-4 pour `MFZ` sous charge horizontale).
